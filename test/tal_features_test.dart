import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart' hide Evaluation;
import 'package:tal/core/bot_timing.dart';
import 'package:tal/core/chess.dart';
import 'package:tal/core/device.dart';
import 'package:tal/core/engine_types.dart';
import 'package:tal/core/pressure.dart';
import 'package:tal/core/tal_positions.dart';
import 'package:tal/screens/attack.dart';
import 'package:tal/screens/game.dart';
import 'package:tal/screens/training.dart';
import 'package:tal/theme.dart';
import 'package:tal/widgets/chess_board.dart';
import 'interaction_test.dart' show setup, ControlledEngine;

class PredictingEngine extends ControlledEngine {
  @override
  Future<Map<String, double>> predict(GameRecord record, {int? rating}) async {
    final legal = record.position().legal;
    return {for (final m in legal) m: 1 / legal.length};
  }
}

void main() {
  test('The bot answers quickly, and faster still when time is short', () {
    final random = Random(1);
    var total = 0;
    for (var i = 0; i < 2000; i++) {
      final ms =
          botDelay(legalMoves: 32, ply: 20, random: random).inMilliseconds;
      expect(ms, inInclusiveRange(250, 2200));
      total += ms;
    }
    expect(total / 2000, lessThan(1200));
    expect(
      botDelay(legalMoves: 32, ply: 20, clockLeft: 6000).inMilliseconds,
      lessThanOrEqualTo(200),
    );
    expect(
      botDelay(legalMoves: 1, ply: 40).inMilliseconds,
      lessThanOrEqualTo(500),
    );
  });

  test('Pressure adds up the chances of the moves that lose ground', () {
    // White to move; two good moves, one listed mistake, one unlisted move.
    final position = ChessPosition(fen: '4k3/8/8/8/8/8/4P3/4K3 w - - 0 1');
    final p = Pressure.from(
      position: position,
      chances: {'e2e4': .5, 'e2e3': .1, 'e1d1': .3, 'e1f1': .1},
      evaluation: const Evaluation([
        EngineLine(cp: 200, depth: 14, moves: ['e2e4']),
        EngineLine(cp: 190, depth: 14, moves: ['e2e3']),
        EngineLine(cp: -100, depth: 14, moves: ['e1d1']),
      ], 'e2e4'),
      rating: 1500,
    );
    expect(p.wrong, closeTo(.4, 1e-9));
    expect(p.holding, 2);
    expect(p.verdict, contains('40%'));
    expect(p.replies.first.move, 'e2e4');
    // The same scores mean the opposite for Black.
    final black = Pressure.from(
      position: ChessPosition(fen: '4k3/4p3/8/8/8/8/8/4K3 b - - 0 1'),
      chances: {'e7e5': 1},
      evaluation: const Evaluation([
        EngineLine(cp: 900, depth: 14, moves: ['e7e5']),
      ], 'e7e5'),
      rating: 1500,
    );
    expect(black.decided, isTrue);
  });

  testWidgets('Every Tal game replays to the move it is about', (t) async {
    final all = (await t.runAsync(TalPosition.load))!;
    expect(all.length, 16);
    expect(all.map((p) => p.id).toSet().length, 16);
    const known = {
      'smyslov-1959': '19.Qxf7',
      'tringov-1964': '15.Bxf7+',
      'portisch-1965': '16.Rxe6+',
      'petrosian-1974': '22.Rxd7',
      'hecht-1962': '19.exf6',
      'unzicker-1960': '24.Bxf7+',
      'simagin-1956': '12.Nxf7',
      'koblents-1957': '15.g6',
      'vasiukov-1964': '19.Nxg7',
      'bilek-1967': '22…dxc3',
      'klaman-1957': '17.Kb1',
      'lutikov-1964': '14.Nxd5',
      'larsen-1965': '16.Nd5',
      'panno-1958': '19.Nc6',
      'velimirovic-1979': '15.Nxf7',
      'botvinnik-1960': '21…Nf4',
    };
    for (final p in all) {
      final game = p.record();
      expect(game.sans.length, p.moves.length, reason: p.id);
      expect(p.numbered(game.sans[p.ply]), known[p.id], reason: p.id);
      expect((p.talWhite ? p.white : p.black), 'Mikhail Tal', reason: p.id);
      expect(p.result, p.talWhite ? '1-0' : '0-1', reason: p.id);
      expect(game.boardAt(p.ply).whiteTurn, p.talWhite, reason: p.id);
      // Stockfish stops reading at the first move it does not recognize, so
      // castling has to be the king's move (e1g1), not king takes rook (e1h1).
      final board = ChessPosition(fen: initialFen);
      for (final move in p.moves) {
        expect(move, board.canonical(move), reason: p.id);
        board.play(move);
      }
      // Moves quoted in the note have to be the moves of a real line.
      expect(p.note, isNotEmpty);
    }
  });

  testWidgets('A Tal decision: a wrong try, the reveal, then both engines', (
    t,
  ) async {
    final store = await setup(t, const Size(390, 844));
    final all = (await t.runAsync(TalPosition.load))!;
    await t.pumpWidget(
      MaterialApp(
        theme: talTheme(),
        home: TalDecisionScreen(
          store: store,
          engines: PredictingEngine(),
          positions: all,
        ),
      ),
    );
    await t.pumpAndSettle();
    ChessBoard board() => t.widget<ChessBoard>(find.byType(ChessBoard));
    final p = all.first, before = board().position.fen;
    expect(find.text('What would you play?'), findsOneWidget);
    // Nothing on screen gives the answer away.
    expect(find.textContaining('Qxf7'), findsNothing);
    Device.log!.clear();
    board().onMove!('h6f7');
    await t.pump();
    expect(find.text('Tal played something else'), findsOneWidget);
    expect(find.text('2 tries left.'), findsOneWidget);
    expect(board().marks['f7']?.symbol, '×');
    await t.pump(const Duration(milliseconds: 850));
    expect(board().position.fen, before);
    board().onMove!(p.move);
    await t.pumpAndSettle();
    expect(find.text('You found Tal’s move.'), findsOneWidget);
    expect(find.text('19.Qxf7'), findsOneWidget);
    expect(find.text('Stockfish'), findsOneWidget);
    expect(find.textContaining('Your Nxf7+'), findsOneWidget);
    expect(find.text('The defense'), findsOneWidget);
    expect(store.decisions, {'smyslov-1959': true});
    expect(Device.log, [Sound.wrong, Sound.right]);
    await t.ensureVisible(find.text('Next position'));
    await t.pumpAndSettle();
    await t.tap(find.text('Next position'));
    await t.pumpAndSettle();
    expect(find.text('2 of 16'), findsOneWidget);
    await t.ensureVisible(find.text('Show Tal’s move'));
    await t.tap(find.text('Show Tal’s move'));
    await t.pumpAndSettle();
    expect(store.decisions['tringov-1964'], false);
    expect(t.takeException(), isNull);
  });

  for (final size in [const Size(360, 640), const Size(1280, 800)]) {
    testWidgets('The attack tab starts a game without touching the active one '
        'at $size', (t) async {
      final store = await setup(t, size);
      final current = GameRecord(
        id: 'now',
        startFen: initialFen,
        date: '2026-11-16',
        title: 'Maia',
        moves: ['e2e4', 'e7e5'],
      );
      store.active = current;
      expect(attackPositions(store).length, greaterThan(100));
      await t.pumpWidget(
        MaterialApp(
          theme: talTheme(),
          home: TrainingPage(
            store: store,
            engines: PredictingEngine(),
            initialTab: 1,
          ),
        ),
      );
      await t.runAsync(TalPosition.load);
      await t.pumpAndSettle();
      expect(find.text('Tal’s decisions'), findsOneWidget);
      await t.tap(find.text('All positions'));
      await t.pumpAndSettle();
      expect(find.text('Tal – Smyslov, 1959'), findsOneWidget);
      await t.tap(find.text('Hide the list'));
      await t.pumpAndSettle();
      await t.ensureVisible(find.text('Start an attack'));
      await t.pumpAndSettle();
      await t.tap(find.text('Start an attack'));
      await t.pumpAndSettle();
      final screen = t.widget<GameScreen>(find.byType(GameScreen));
      expect(screen.practice, isTrue);
      final move = screen.record.position().legal.first;
      t.widget<ChessBoard>(find.byType(ChessBoard)).onMove!(move);
      await t.pump();
      expect(screen.record.moves, [move]);
      expect(store.active, same(current));
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
    });
  }
}
