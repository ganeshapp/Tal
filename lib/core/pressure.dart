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
          : '$percent% of players rated $rating go wrong here.';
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
    double value(EngineLine l) => winningChances(sign * l.cp);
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
