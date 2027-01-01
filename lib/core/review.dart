import 'dart:math';
import 'chess.dart';
import 'engine_types.dart';
import 'openings.dart';

// Use the same reference for both colors and every opponent level. The
// selected bot's rating tells us nothing about the player's own strength.
const greatReferenceRating = 1800;

/// A large gap tells us what it costs to miss a move. Maia estimates how
/// easy it is to find. Only ask for a prediction on credible candidates.
Future<MoveReview> reviewWithDifficulty(
  EngineService engines,
  GameRecord game,
  int ply,
  Evaluation before,
  Evaluation after,
) async {
  final review = reviewMove(game, ply, before, after);
  if (review.label != 'Best' ||
      review.played != before.best ||
      game.chess960 ||
      game.resultAt(ply + 1) != '*' ||
      review.depth < 16 ||
      before.lines.length < 2 ||
      before.lines.first.moves.firstOrNull != review.played) {
    return review;
  }

  // Use the actual preceding capture, including en passant and promotions.
  // A move to the same square after a quiet move isn't a recapture.
  if (ply > 0 &&
      game.moves[ply - 1].substring(2, 4) == review.played.substring(2, 4) &&
      game.sans[ply - 1].contains('x')) {
    return review;
  }

  final second = before.lines[1];
  final alternative = second.moves.firstOrNull;
  if (second.depth != before.depth ||
      alternative == null ||
      alternative == review.played) {
    return review;
  }
  final sign = game.whiteAt(ply) ? 1 : -1;
  final top = winningChances(sign * review.beforeCp);
  final confirmed = winningChances(sign * review.afterCp);
  final runnerUp = winningChances(sign * second.cp);
  // Confirm the advantage on both sides of the move. A best move has zero
  // recorded loss even when a deeper search refutes the original score.
  final floor = min(top, confirmed);
  if (floor < 35 || floor - runnerUp < 20) return review;

  final legal = game.boardAt(ply).legal;
  if (legal.length < 3 || !legal.contains(alternative)) return review;
  final history = GameRecord(
    id: game.id,
    startFen: game.startFen,
    date: game.date,
    title: game.title,
    rating: greatReferenceRating,
    moves: game.moves.take(ply).toList(),
  );
  final Map<String, double> predictions;
  try {
    predictions = await engines.predict(history, rating: greatReferenceRating);
  } catch (_) {
    // Human difficulty is optional. A model failure must not stop review.
    return review;
  }
  final probability = predictions[review.played];
  if (probability == null ||
      !probability.isFinite ||
      probability < 0 ||
      probability > .25 ||
      !legal.any((m) => (predictions[m] ?? 0) > probability)) {
    return review;
  }
  return review.asGreat((
    rating: greatReferenceRating,
    probability: probability,
    alternative: alternative,
    gap: top - runnerUp,
  ));
}

/// Stockfish alone can identify the best move, but cannot award Great.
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
  final beforeWp = winningChances(sign * before.cp);
  final afterWp = winningChances(sign * after.cp);
  final played = game.moves[ply];
  final book =
      !game.chess960 && openingLibrary.containsMove(position.fen, played);
  final mating =
      next.over &&
      next.result != '1/2-1/2' &&
      ((next.result == '1-0') == position.whiteTurn);
  // Search depth changes can move the evaluation even when the best move is played.
  final loss =
      mating || played == before.best ? 0.0 : max(0.0, beforeWp - afterWp);
  final sacrifice =
      !book &&
      !mating &&
      _soundSacrifice(
        position,
        next,
        played,
        before,
        after,
        loss,
        beforeWp,
        afterWp,
      );
  return MoveReview(
    ply: ply,
    played: played,
    best: mating ? played : before.best,
    label:
        mating
            ? 'Best'
            : book
            ? 'Book'
            : played != before.best && loss < 1 && !sacrifice
            ? 'Good'
            : classifyMove(
              loss: loss,
              sacrifice: sacrifice,
              missedWin: beforeWp >= 80 && afterWp < 60,
            ),
    loss: loss,
    beforeCp: before.cp,
    afterCp: after.cp,
    beforeMate: before.mate,
    afterMate: after.mate,
    depth: terminal != null ? before.depth : min(before.depth, after.depth),
    opening: book ? openingLibrary.at(next.fen)?.name : null,
  );
}

/// Deliberately narrow: an engine-supported offer of the moved minor/major
/// piece which the best reply can accept for a real material gain. A quiet move
/// followed by a trade elsewhere is not a sacrifice. Neither is an equal trade,
/// even if the engine's PV stops just before the recapture.
bool _soundSacrifice(
  ChessPosition beforePosition,
  ChessPosition afterPosition,
  String played,
  Evaluation before,
  Evaluation after,
  double loss,
  double beforeWp,
  double afterWp,
) {
  if (loss >= 1 ||
      before.depth < 16 ||
      after.depth < 16 ||
      afterWp < 50 ||
      beforeWp >= 90 ||
      after.lines.isEmpty ||
      beforeWp - afterWp >= 2) {
    return false;
  }
  final sign = beforePosition.whiteTurn ? 1 : -1;
  final supported =
      played == before.best ||
      before.lines.any(
        (l) =>
            l.depth == before.depth &&
            l.moves.firstOrNull == played &&
            sign * (before.cp - l.cp) <= 20,
      );
  if (!supported) return false;
  final from = played.substring(0, 2), to = played.substring(2, 4);
  final piece = beforePosition.pieces[from]?.toLowerCase();
  if (!const ['n', 'b', 'r', 'q'].contains(piece)) return false;
  final reply = after.lines.first.moves.firstOrNull;
  if (reply == null ||
      reply.substring(2, 4) != to ||
      !afterPosition.legal.contains(reply)) {
    return false;
  }
  final afterCapture = ChessPosition(
    fen: afterPosition.fen,
    chess960: afterPosition.chess960,
  );
  afterCapture.play(reply);
  // Evaluate the complete exchange on this square, including every legal
  // recapture and the option to stop. This is independent of PV truncation.
  final replyGain =
      sign * (material(afterPosition.fen) - material(afterCapture.fen));
  final recaptureGain = _exchangeGain(afterCapture, to, <String, int>{});
  final initialGain =
      sign * (material(afterPosition.fen) - material(beforePosition.fen));
  return replyGain - recaptureGain - initialGain >= 200;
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
