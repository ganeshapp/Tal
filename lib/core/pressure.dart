import 'dart:math';
import 'chess.dart';
import 'engine_types.dart';

typedef Reply = ({String move, double chance, double loss});

/// How hard a position is for the side to move: Maia says what people of a
/// rating play, Stockfish says which of those moves hold.
class Pressure {
  /// A reply counts as wrong when it gives up this many winning-chance points,
  /// the same line the game review draws for a mistake.
  static const mistake = 10.0;

  /// Below this there is nothing left to go wrong with.
  static const lost = 12.0;
  final int rating, holding, legal;
  final double wrong, chances;
  final String best;
  final List<Reply> replies;
  const Pressure({
    required this.rating,
    required this.wrong,
    required this.chances,
    required this.holding,
    required this.legal,
    required this.best,
    required this.replies,
  });

  int get percent => (wrong * 100).round();
  bool get decided => chances < lost;
  String get verdict =>
      decided
          ? 'Already lost, even with the best defense.'
          : legal == 1
          ? 'There is only one legal reply.'
          : 'Maia $rating · $percent% estimated mistake risk';
  String get detail =>
      decided || legal == 1
          ? ''
          : holding == 1
          ? 'Only 1 of $legal moves holds.'
          : '$holding of $legal moves hold.';

  /// Combines the two engines' answers. A move Stockfish ran out of time for is
  /// at least as bad as the worst one it listed.
  factory Pressure.from({
    required ChessPosition position,
    required Map<String, double> chances,
    required Evaluation evaluation,
    required int rating,
  }) {
    final sign = position.whiteTurn ? 1 : -1;
    double value(EngineLine l) => expectedPoints(sign * l.cp, rating);
    final top = evaluation.lines.isEmpty ? 50.0 : value(evaluation.lines.first);
    final losses = <String, double>{
      for (final l in evaluation.lines)
        if (l.moves.isNotEmpty) l.moves.first: max(0.0, top - value(l)),
    };
    final worst = losses.values.fold(0.0, max);
    final replies = <Reply>[
      for (final e in chances.entries)
        (move: e.key, chance: e.value, loss: losses[e.key] ?? worst),
    ]..sort((a, b) => b.chance.compareTo(a.chance));
    return Pressure(
      rating: rating,
      wrong: replies
          .where((r) => r.loss >= mistake)
          .fold(0.0, (sum, r) => sum + r.chance),
      chances: top,
      holding: replies.where((r) => r.loss < mistake).length,
      legal: replies.length,
      best: evaluation.best,
      replies: replies,
    );
  }
}

/// Measures the position at the end of [record], or null when the game is over
/// or Maia does not know the variant.
Future<Pressure?> measurePressure(
  EngineService engines,
  GameRecord record, {
  required int rating,
}) async {
  final position = record.position();
  if (position.over || record.chess960) return null;
  final chances = await engines.predict(record, rating: rating);
  // Every reply gets its own score: the one people fall for may be far down.
  final evaluation = await engines.evaluate(
    record,
    depth: 14,
    lines: position.legal.length,
  );
  return Pressure.from(
    position: position,
    chances: chances,
    evaluation: evaluation,
    rating: rating,
  );
}

/// Look at Maia's three most probable replies, not Stockfish's three best.
/// A move missing from MultiPV gets no credit until a targeted search
/// verifies its cost. Unchecked probability is never counted as a mistake.
Future<TrickyEvidence?> verifyTrap(
  EngineService engines,
  GameRecord history,
  Evaluation after, {
  bool Function()? cancelled,
}) async {
  final board = history.position();
  final rating = history.levelFor(board.whiteTurn);
  final sign = board.whiteTurn ? 1 : -1;
  double points(int cp) => expectedPoints(sign * cp, rating);
  final top = points(after.cp);
  if (history.chess960 ||
      board.over ||
      board.legal.length < 2 ||
      after.depth < 14 ||
      top < Pressure.lost ||
      top > 100 - Pressure.lost ||
      after.lines.first.moves.firstOrNull != after.best ||
      !board.legal.contains(after.best)) {
    return null;
  }

  final chances = await engines.predict(history, rating: rating);
  if (chances.isEmpty ||
      chances.entries.any(
        (e) => !board.legal.contains(e.key) || !e.value.isFinite || e.value < 0,
      ) ||
      (chances.values.reduce((a, b) => a + b) - 1).abs() > .0001) {
    return null;
  }
  final ordered =
      chances.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
  final scored = {
    for (final l in after.lines)
      if (l.depth == after.depth && l.moves.isNotEmpty) l.moves.first: l,
  };
  final candidates =
      ordered.take(3).where((e) {
        if (e.key == after.best || e.value <= 0) return false;
        final known = scored[e.key];
        return known == null || top - points(known.cp) >= Pressure.mistake;
      }).toList();
  const minimum = .50;
  double remaining = candidates.fold(0.0, (sum, e) => sum + e.value);
  double risk = 0;
  ({String move, String punish, double cost})? trap;
  for (final reply in candidates) {
    if (risk + remaining < minimum || (cancelled?.call() ?? false)) return null;
    remaining -= reply.value;
    final child = board.copy()..play(reply.key);
    if (child.over) continue;
    final known = scored[reply.key];
    int cp;
    String punish;
    if (known != null && known.moves.length >= 2) {
      cp = known.cp;
      punish = known.moves[1];
    } else {
      final branch = history.copy()..moves.add(reply.key);
      final eval = await engines.evaluate(branch, depth: 14, lines: 1);
      if ((cancelled?.call() ?? false) ||
          eval.depth < 14 ||
          eval.lines.first.moves.firstOrNull != eval.best) {
        continue;
      }
      cp = eval.cp;
      punish = eval.best;
    }
    final cost = top - points(cp);
    if (cost < Pressure.mistake || !child.legal.contains(punish)) continue;
    risk += reply.value;
    trap ??= (move: reply.key, punish: punish, cost: cost);
  }
  if (trap == null || risk < minimum) return null;
  return (
    rating: rating,
    risk: risk.clamp(0.0, 1.0),
    defense: after.best,
    trap: trap.move,
    punish: trap.punish,
    cost: trap.cost,
  );
}
