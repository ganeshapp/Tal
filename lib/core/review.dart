import 'dart:math';
import 'chess.dart';
import 'engine_types.dart';
import 'openings.dart';
import 'pressure.dart';

bool _recapture(GameRecord game, int ply) =>
    ply > 0 &&
    game.moves[ply - 1].substring(2, 4) == game.moves[ply].substring(2, 4) &&
    game.sans[ply - 1].contains('x');

/// Stockfish grades the decision. Maia independently estimates the difficulty
/// of *replying* to that decision, without seeing what happened in the game.
Future<MoveReview> reviewWithDifficulty(
  EngineService engines,
  GameRecord game,
  int ply,
  Evaluation before,
  Evaluation after, {
  bool Function()? cancelled,
}) async {
  final grade = reviewMove(game, ply, before, after);
  if (game.chess960 ||
      grade.label == 'Book' ||
      grade.loss >= 10 ||
      grade.depth < 14 ||
      game.resultAt(ply + 1) != '*' ||
      _recapture(game, ply) ||
      (cancelled?.call() ?? false)) {
    return grade;
  }
  final post = game.boardAt(ply + 1);
  if (post.legal.length < 2 || !_posesProblem(game, ply, post)) return grade;
  final history = GameRecord(
    id: game.id,
    startFen: game.startFen,
    date: game.date,
    title: game.title,
    rating: game.rating,
    humanWhite: game.humanWhite,
    reviewRating: game.reviewRating,
    moves: game.moves.take(ply + 1).toList(),
  );
  try {
    final trick = await verifyTrap(
      engines,
      history,
      after,
      cancelled: cancelled,
    );
    if (trick != null) return grade.withTrick(trick);
  } on Exception {
    // An unavailable model or optional follow-up search must never block review.
  } on StateError {
    // The engine can be closed while the review screen is being dismissed.
  } on UnsupportedError {
    // Some platforms only provide the position evaluation.
  }
  return grade;
}

/// A forcing move, a real material offer or a new attack on a piece, including
/// discovered attacks. A quiet shuffle in a complex position isn't enough.
bool _posesProblem(GameRecord game, int ply, ChessPosition post) {
  final pre = game.boardAt(ply);
  if (pre.legal.length < 2) return false;
  final san = game.sans[ply];
  if (san.startsWith('O-O')) return false;
  if (post.inCheck || san.contains('x') || san.contains('=')) return true;
  final old = pre.rules.board, board = post.rules.board;
  final attacker = pre.rules.turn;
  for (final square
      in board.bySide(post.rules.turn).diff(board.pawns).squares) {
    final previous = old.attacksTo(square, attacker);
    if (board.attacksTo(square, attacker).diff(previous).isNotEmpty) {
      return true;
    }
  }
  final to = game.moves[ply].substring(2, 4);
  return _exchangeGain(post, to, {}) > 0;
}

/// Grade with the mover's own level. Scores in storage remain White-centric.
MoveReview reviewMove(
  GameRecord game,
  int ply,
  Evaluation before,
  Evaluation searchedAfter,
) {
  final position = game.boardAt(ply);
  final next = game.position(ply + 1);
  final terminal = terminalEvaluation(next);
  final after = terminal ?? searchedAfter;
  final sign = position.whiteTurn ? 1 : -1;
  final rating = game.levelFor(position.whiteTurn);
  double value(int cp) => expectedPoints(sign * cp, rating);
  final beforeWp = value(before.cp), afterWp = value(after.cp);
  final played = game.moves[ply];
  final book =
      !game.chess960 && openingLibrary.containsMove(position.fen, played);
  final mating = next.checkmate;
  final best = mating || played == before.best;
  // Compare alternatives from the same search when available. Never charge
  // the engine's first choice for score drift in the following position.
  final candidate =
      before.lines
          .where(
            (l) => l.depth == before.depth && l.moves.firstOrNull == played,
          )
          .firstOrNull;
  final playedWp =
      candidate != null && terminal == null ? value(candidate.cp) : afterWp;
  final loss = best ? 0.0 : max(0.0, beforeWp - playedWp);
  final depth =
      terminal != null ? before.depth : min(before.depth, after.depth);
  String label;
  GreatEvidence? great;
  if (mating) {
    label = 'Best';
  } else if (book) {
    label = 'Book';
  } else {
    label = classifyMove(
      loss: loss,
      best: best,
      missedWin: beforeWp >= 80 && playedWp < 60,
    );
    if (terminal == null &&
        depth >= 16 &&
        loss < 2 &&
        candidate != null &&
        !_recapture(game, ply) &&
        position.legal.length >= 3 &&
        before.lines.first.moves.firstOrNull == before.best) {
      final second = before.lines.elementAtOrNull(1);
      final other = second?.moves.firstOrNull;
      final alternative =
          second != null &&
                  second.depth == before.depth &&
                  other != null &&
                  other != before.best &&
                  position.legal.contains(other)
              ? value(second.cp)
              : null;
      final floor = min(playedWp, afterWp);
      final gap = alternative == null ? 0.0 : floor - alternative;
      final gain = sign * (material(next.fen) - material(position.fen));
      final to = played.substring(2, 4);
      final exchange = gain - _exchangeGain(next, to, {});
      final competingWin = best ? alternative : beforeWp;
      if (floor >= 50 &&
          beforeWp - afterWp < 2 &&
          (competingWin ?? beforeWp) < 85 &&
          _soundSacrifice(position, next, played, after, exchange, gap, best)) {
        label = 'Brilliant';
      } else if (best &&
          other != null &&
          alternative != null &&
          floor >= 35 &&
          exchange < 300) {
        // Compare with the position BEFORE the opponent's mistake to tell a
        // conversion or save from an already established advantage.
        final previous =
            game.reviews.where((r) => r.ply == ply - 1).firstOrNull;
        final prior = previous == null ? null : value(previous.beforeCp);
        final saved =
            prior != null && prior <= 30 && floor >= 45 && alternative < 40;
        final converted =
            prior != null && prior <= 55 && floor >= 75 && alternative < 65;
        if ((gap >= 18 && alternative < 70) ||
            (gap >= 10 && (saved || converted))) {
          great = (
            reason:
                saved
                    ? 'Saved the position'
                    : converted
                    ? 'Seized a winning chance'
                    : 'Only good move',
            alternative: other,
            gap: gap,
          );
          label = 'Great';
        }
      }
    }
  }
  return MoveReview(
    ply: ply,
    played: played,
    best: mating ? played : before.best,
    label: label,
    loss: loss,
    beforeCp: before.cp,
    afterCp: after.cp,
    beforeMate: before.mate,
    afterMate: after.mate,
    depth: depth,
    opening: book ? openingLibrary.at(next.fen)?.name : null,
    great: great,
  );
}

/// Count the complete exchange, including what the first move captures.
/// A rook for a bishop costs 170 cp. A bishop for a knight costs only 10.
bool _soundSacrifice(
  ChessPosition pre,
  ChessPosition post,
  String move,
  Evaluation after,
  int exchange,
  double gap,
  bool best,
) {
  if (exchange > -150 || after.lines.isEmpty) return false;
  final piece = pre.pieces[move.substring(0, 2)]?.toLowerCase();
  if (!const ['n', 'b', 'r', 'q'].contains(piece)) return false;
  final board = pre.rules.board;
  final endgame = board.occupied.diff(board.pawns).diff(board.kings).size <= 6;
  if (endgame && (!best || gap < 10)) return false;
  // The best defense must actually be able to bank material. An unrelated
  // capture, a pinned attacker, or an equal swap cannot qualify.
  final reply = after.lines.first.moves.firstOrNull;
  final to = move.substring(2, 4);
  if (reply == null ||
      reply != after.best ||
      !post.legal.contains(reply) ||
      reply.substring(2, 4) != to) {
    return false;
  }
  final captured = post.copy()..play(reply);
  final sign = pre.whiteTurn ? 1 : -1;
  return sign * (material(pre.fen) - material(captured.fen)) -
          _exchangeGain(captured, to, {}) >=
      150;
}

int _exchangeGain(
  ChessPosition position,
  String target,
  Map<String, int> cache,
) {
  final key = position.fen;
  if (cache.containsKey(key)) return cache[key]!;
  final occupant = position.pieces[target];
  if (occupant == null || occupant.toLowerCase() == 'k') return 0;
  var best = 0;
  final sign = position.whiteTurn ? 1 : -1;
  final balance = material(position.fen);
  for (final move in position.legal.where((m) => m.substring(2, 4) == target)) {
    final next = ChessPosition(fen: position.fen, chess960: position.chess960)
      ..play(move);
    final gain = sign * (material(next.fen) - balance);
    best = max(best, gain - _exchangeGain(next, target, cache));
  }
  return cache[key] = best;
}
