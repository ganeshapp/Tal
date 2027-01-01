import 'package:flutter/material.dart';
import '../core/chess.dart';
import '../theme.dart';
import 'chess_controls.dart';

enum ReviewChoice { defense, trap, punish, alternative }

/// A comparison uses the cached evidence, so it also works when the user
/// revisits an old game with live analysis turned off.
class TrickySheet extends StatelessWidget {
  final GameRecord game;
  final MoveReview review;
  const TrickySheet({super.key, required this.game, required this.review});

  @override
  Widget build(BuildContext context) {
    final trick = review.trick!;
    final board = game.boardAt(review.ply + 1);
    final defense = board.san(trick.defense);
    final trap = board.san(trick.trap);
    final punish = (board.copy()..play(trick.trap)).san(trick.punish);
    final alternate = review.great?.alternative ?? review.best;
    final cost = review.loss.toStringAsFixed(1);
    final share = (trick.risk * 100).floor();
    final purple = reviewColor('Tricky');

    Widget choice(
      ReviewChoice action,
      String move,
      String description,
      Color color,
    ) => ListTile(
      key: ValueKey('reply-${action.name}'),
      onTap: () => Navigator.pop(context, action),
      contentPadding: EdgeInsets.zero,
      leading: SizedBox(
        width: 80,
        child: FittedBox(
          alignment: Alignment.centerLeft,
          fit: BoxFit.scaleDown,
          child: Text(
            move,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ),
      ),
      title: Text(description, style: const TextStyle(fontSize: 14)),
      trailing: const Icon(Icons.chevron_right, size: 20),
    );

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 14),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${game.sans[review.ply]}  !?  Tricky',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: purple,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Close',
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close, size: 20),
                ),
              ],
            ),
            Text(
              'Maia ${trick.rating} assigns at least $share% probability to replies that cost the defender 10 or more points of expected score.',
              style: TextStyle(fontSize: 13, height: 1.4, color: muted),
            ),
            const SizedBox(height: 10),
            choice(
              ReviewChoice.trap,
              '$trap?',
              'Tempting reply · −${trick.cost.toStringAsFixed(1)} pts',
              bad,
            ),
            choice(ReviewChoice.punish, punish, 'Punish $trap', purple),
            const Divider(height: 1),
            choice(ReviewChoice.defense, defense, 'Best defense', good),
            if (alternate.isNotEmpty && alternate != review.played) ...[
              const Divider(height: 1),
              choice(
                ReviewChoice.alternative,
                game.boardAt(review.ply).san(alternate),
                review.great != null
                    ? 'Next best · −${review.great!.gap.toStringAsFixed(1)} pts'
                    : 'Engine choice · saves $cost pts',
                ink,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
