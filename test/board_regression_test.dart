import 'package:chessground/chessground.dart' show PieceWidget;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tal/core/chess.dart';
import 'package:tal/screens/game.dart';
import 'package:tal/theme.dart';
import 'package:tal/widgets/chess_board.dart';
import 'interaction_test.dart' show setup, square, sample, ControlledEngine;

void main() {
  for (final dragging in [false, true]) {
    testWidgets(
      'Bot reply preserves ${dragging ? 'a held piece' : 'selection'}',
      (t) async {
        final store = await setup(t, const Size(390, 844));
        final engine = ControlledEngine();
        final game =
            sample()
              ..moves.clear()
              ..reviews.clear();
        await t.pumpWidget(
          MaterialApp(
            theme: talTheme(),
            home: GameScreen(store: store, engines: engine, record: game),
          ),
        );
        await t.pumpAndSettle();
        await t.tapAt(square(t, 'e2'));
        await t.pump();
        await t.tapAt(square(t, 'e4'));
        await t.pumpAndSettle();
        TestGesture? gesture;
        if (dragging) {
          gesture = await t.startGesture(square(t, 'g1'));
          await gesture.moveBy(const Offset(5, -15));
        } else {
          await t.tapAt(square(t, 'g1'));
        }
        await t.pump();
        engine.replies.first.complete('e7e5');
        await t.pumpAndSettle();
        expect(game.moves, ['e2e4', 'e7e5']);
        if (gesture != null) {
          await gesture.moveTo(square(t, 'f3'));
          await gesture.up();
        } else {
          await t.tapAt(square(t, 'f3'));
        }
        await t.pumpAndSettle();
        expect(game.moves, ['e2e4', 'e7e5', 'g1f3']);
        expect(t.takeException(), isNull);
        await t.pumpWidget(const SizedBox());
      },
    );
  }

  for (final dragging in [false, true]) {
    testWidgets(
      'A ${dragging ? 'held' : 'selected'} piece that is captured is let go',
      (t) async {
        final store = await setup(t, const Size(390, 844));
        final engine = ControlledEngine();
        final game = GameRecord(
          id: 'capture',
          date: '2026-11-17',
          title: 'Maia',
          startFen: '4k3/8/8/3p4/2B5/8/6PP/6K1 b - - 0 1',
        );
        await t.pumpWidget(
          MaterialApp(
            theme: talTheme(),
            home: GameScreen(store: store, engines: engine, record: game),
          ),
        );
        await t.pumpAndSettle();
        TestGesture? gesture;
        if (dragging) {
          gesture = await t.startGesture(square(t, 'c4'));
          await gesture.moveBy(const Offset(15, 0));
        } else {
          await t.tapAt(square(t, 'c4'));
        }
        await t.pump();
        engine.replies.single.complete('d5c4');
        await t.pumpAndSettle();
        if (gesture != null) {
          await gesture.moveTo(square(t, 'e6'));
          await gesture.up();
        } else {
          await t.tapAt(square(t, 'e6'));
        }
        await t.pumpAndSettle();
        expect(game.moves, ['d5c4']);
        // The board still answers afterwards.
        await t.tapAt(square(t, 'g2'));
        await t.pump();
        await t.tapAt(square(t, 'g4'));
        await t.pumpAndSettle();
        expect(game.moves, ['d5c4', 'g2g4']);
        expect(t.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'A dropped piece lands on its square without a second animation',
    (t) async {
      await setup(t, const Size(500, 700));
      final pos = ChessPosition();
      String? last;
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StatefulBuilder(
              builder:
                  (_, set) => Center(
                    child: SizedBox(
                      width: 400,
                      child: ChessBoard(
                        position: pos,
                        lastMove: last,
                        onMove:
                            (move) => set(() {
                              pos.play(move);
                              last = move;
                            }),
                      ),
                    ),
                  ),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      final gesture = await t.startGesture(square(t, 'e2'));
      await gesture.moveBy(const Offset(4, -20));
      await t.pump();
      final target = square(t, 'e4');
      await gesture.moveTo(target);
      await gesture.up();
      await t.pump();
      expect(last, 'e2e4');
      bool landed() => find
          .byType(PieceWidget)
          .evaluate()
          .map((e) => t.getCenter(find.byWidget(e.widget)))
          .any((c) => (c - target).distance < .5);
      expect(landed(), isTrue);
      await t.pump(const Duration(milliseconds: 60));
      expect(landed(), isTrue);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets('A screen reader can read the board and play a move', (t) async {
    await setup(t, const Size(500, 700));
    final handle = t.ensureSemantics();
    final pos = ChessPosition();
    String? played;
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 400,
              child: ChessBoard(position: pos, onMove: (m) => played = m),
            ),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    final knight = find.bySemanticsLabel('g1 white knight');
    expect(knight, findsOneWidget);
    expect(find.bySemanticsLabel('e4 empty'), findsOneWidget);
    t.semantics.tap(find.semantics.byLabel('g1 white knight'));
    await t.pump();
    t.semantics.tap(find.semantics.byLabel('f3 empty'));
    await t.pump();
    expect(played, 'g1f3');
    handle.dispose();
  });
}
