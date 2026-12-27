import 'package:flutter/material.dart';
import '../core/chess.dart';
import '../theme.dart';
import 'chess_board.dart';

/// The words for a finished game, always from the person's side.
({String title, String detail, Color color}) resultWords(GameRecord record) {
  final ending = record.ending.isEmpty ? 'Game over' : record.ending;
  final won = record.outcome == 'Won', draw = record.outcome == 'Draw';
  final title =
      draw
          ? 'Draw'
          : won
          ? 'You won'
          : 'You lost';
  final detail = switch (ending) {
    'Checkmate' =>
      won
          ? 'Checkmate. The ${record.humanWhite ? 'black' : 'white'} king has no way out.'
          : 'Checkmate. Your king has no way out.',
    'Resignation' => won ? '${record.botName} resigned.' : 'You resigned.',
    'Time' =>
      won ? '${record.botName} ran out of time.' : 'You ran out of time.',
    'Stalemate' => 'Stalemate. There is no legal move, but no check either.',
    'Threefold repetition' => 'The same position came up three times.',
    'Fifty-move rule' => 'Fifty moves without a capture or a pawn move.',
    'Insufficient material' => 'Neither side has enough left to checkmate.',
    _ => ending,
  };
  return (
    title: title,
    detail: detail,
    color:
        draw
            ? muted
            : won
            ? good
            : bad,
  );
}

/// Badges for the kings in the final position.
Map<String, BoardMark> resultMarks(GameRecord record, ChessPosition position) {
  if (record.result == '*') return const {};
  const lost = Color(0xFFB53A35), even = Color(0xFF687067);
  return {
    for (final e in position.pieces.entries)
      if (e.value == 'K' || e.value == 'k')
        if (record.result == '1/2-1/2')
          e.key: const BoardMark('½', even)
        else if ((e.value == 'k') == (record.result == '1-0'))
          e.key: BoardMark(
            record.ending == 'Checkmate' ? '#' : '×',
            lost,
            wash: true,
          ),
  };
}

/// Shown over the board when a game ends. Reviewing is the main way on.
class GameResultCard extends StatelessWidget {
  final GameRecord record;
  final VoidCallback onReview, onClose;
  const GameResultCard({
    super.key,
    required this.record,
    required this.onReview,
    required this.onClose,
  });
  @override
  Widget build(BuildContext context) {
    final words = resultWords(record), draw = record.outcome == 'Draw';
    final whiteWon = record.result == '1-0';
    Widget king(bool white) {
      final beaten = !draw && white != whiteWon;
      return Opacity(
        opacity: beaten ? .75 : 1,
        child: Transform.rotate(
          angle: beaten ? (white ? -1.45 : 1.45) : 0,
          child: PieceImage(piece: white ? 'K' : 'k', size: 52),
        ),
      );
    }

    final moves = (record.moves.length / 2).ceil();
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeOutBack,
      builder:
          (_, t, child) => Opacity(
            opacity: t.clamp(0, 1),
            child: Transform.scale(scale: .86 + .14 * t, child: child),
          ),
      child: Semantics(
        liveRegion: true,
        container: true,
        child: Container(
          key: const ValueKey('game-result'),
          constraints: const BoxConstraints(maxWidth: 320),
          margin: const EdgeInsets.all(14),
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: surface,
            borderRadius: BorderRadius.circular(16),
            boxShadow: const [
              BoxShadow(
                color: Color(0x66000000),
                blurRadius: 24,
                offset: Offset(0, 8),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(height: 6, color: words.color),
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 14, 20, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          king(true),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            child: Text(
                              record.result == '1/2-1/2'
                                  ? '½–½'
                                  : record.result.replaceAll('-', '–'),
                              style: TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.w700,
                                color: ink,
                              ),
                            ),
                          ),
                          king(false),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        words.title,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 28,
                          height: 1.2,
                          fontWeight: FontWeight.w700,
                          color: words.color,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        words.detail,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 14,
                          height: 1.35,
                          color: ink,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '$moves ${moves == 1 ? 'move' : 'moves'}${record.timed ? ' · ${record.timeControl}' : ''}',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 12, color: muted),
                      ),
                      const SizedBox(height: 14),
                      FilledButton.icon(
                        autofocus: true,
                        onPressed: onReview,
                        icon: const Icon(Icons.insights, size: 19),
                        label: const Text('Review this game'),
                      ),
                      TextButton(
                        onPressed: onClose,
                        child: const Text('See the final position'),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Stays on screen after the card is closed.
class GameResultBanner extends StatelessWidget {
  final GameRecord record;
  final VoidCallback onReview;
  const GameResultBanner({
    super.key,
    required this.record,
    required this.onReview,
  });
  @override
  Widget build(BuildContext context) {
    final words = resultWords(record);
    return Container(
      key: const ValueKey('result-banner'),
      padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
      decoration: BoxDecoration(
        color: words.color.withValues(alpha: .14),
        border: Border(left: BorderSide(color: words.color, width: 4)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${words.title} · ${record.result == '1/2-1/2' ? '½–½' : record.result.replaceAll('-', '–')}',
                  style: TextStyle(
                    fontSize: 15,
                    height: 1.25,
                    fontWeight: FontWeight.w700,
                    color: words.color,
                  ),
                ),
                Text(
                  words.detail,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12, height: 1.3, color: ink),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          FilledButton(
            onPressed: onReview,
            style: FilledButton.styleFrom(
              minimumSize: const Size(0, 42),
              padding: const EdgeInsets.symmetric(horizontal: 18),
            ),
            child: const Text('Review'),
          ),
        ],
      ),
    );
  }
}
