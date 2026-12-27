// Renders the main screens for review and for the README.
// Run with: flutter test tool/review_screenshots_test.dart
// TAL_SCREENS chooses another folder than build/screenshots. The pictures in
// docs/screenshots are a selection of them.
import 'dart:io';
import 'package:chessground/chessground.dart' show PieceSet;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart' hide Evaluation;
import 'package:tal/core/chess.dart';
import 'package:tal/core/engine_types.dart';
import 'package:tal/core/tal_positions.dart';
import 'package:tal/main.dart';
import 'package:tal/screens/attack.dart';
import 'package:tal/screens/game.dart';
import 'package:tal/screens/journal.dart';
import 'package:tal/screens/puzzles.dart';
import 'package:tal/screens/settings.dart';
import 'package:tal/screens/training.dart';
import 'package:tal/theme.dart';
import 'package:tal/widgets/chess_board.dart';
import '../test/interaction_test.dart' show setup, ControlledEngine, sample;
import 'render_assets_test.dart' show capture;

/// What Maia 1500 and Stockfish answer after Tal's 19.Qxf7 against Smyslov. A
/// picture of a real game has to show the real numbers.
const smyslovReplies = {
  'f8f7': .80,
  'a2a1': .12,
  'g7h6': .03,
  'c8g4': .01,
  'f6d7': .01,
};
const smyslovScores = {'a2a1': 366, 'd8e7': 492, 'f8e8': 528};
bool _afterSacrifice(GameRecord record) =>
    record.id == 'smyslov-1959' && record.moves.length == 37;

/// Stand-ins for the engines, so that the pictures show filled-in panels.
class PictureEngine extends ControlledEngine {
  @override
  Future<Map<String, double>> predict(GameRecord record, {int? rating}) async {
    final legal = record.position().legal;
    if (_afterSacrifice(record)) {
      final rest = legal.length - smyslovReplies.length;
      return {for (final m in legal) m: smyslovReplies[m] ?? .03 / rest};
    }
    var left = 1.0;
    return {
      for (final m in legal)
        m:
            m == legal.last
                ? left
                : () {
                  final share = left * .4;
                  left -= share;
                  return share;
                }(),
    };
  }

  @override
  Future<Evaluation> evaluate(
    GameRecord record, {
    int? ply,
    int depth = 14,
    int lines = 3,
  }) async {
    final pos = record.position(ply), terminal = terminalEvaluation(pos);
    if (terminal != null) return terminal;
    final legal = pos.legal, sign = pos.whiteTurn ? 1 : -1;
    if (_afterSacrifice(record)) {
      return Evaluation([
        for (final m in {...smyslovScores.keys, ...legal}.take(lines))
          EngineLine(cp: smyslovScores[m] ?? 900, depth: 14, moves: [m]),
      ], 'a2a1');
    }
    return Evaluation([
      for (final (i, m) in legal.take(lines).indexed)
        EngineLine(cp: 40 - sign * i * 60, depth: 18, moves: [m]),
    ], legal.first);
  }
}

const opera =
    'e2e4 e7e5 g1f3 d7d6 d2d4 c8g4 d4e5 g4f3 d1f3 d6e5 f1c4 g8f6 f3b3 d8e7 '
    'b1c3 c7c6 c1g5 b7b5 c3b5 c6b5 c4b5 b8d7 e1c1 a8d8 d1d7 d8d7 h1d1 e7e6 '
    'b5d7 f6d7 b3b8 d7b8 d1d8';

GameRecord operaGame({int? plies, bool white = true, bool clock = false}) =>
    GameRecord(
      id: 'opera',
      startFen: initialFen,
      date: '2026-12-20T18:30:00',
      title: 'Maia 1500',
      humanWhite: white,
      moves: opera.split(' ').take(plies ?? 99).toList(),
      opening: 'Philidor Defense',
      clockBase: clock ? 300 : 0,
      clockIncrement: clock ? 3 : 0,
      clocks: [
        if (clock)
          for (var i = 0; i < (plies ?? 33); i++) 300000 - i * 4300,
      ],
    );

void main() {
  final folder = Platform.environment['TAL_SCREENS'] ?? 'build/screenshots';
  for (final (size, dark) in [
    for (final size in [const Size(390, 844), const Size(1280, 800)])
      for (final dark in [false, true]) (size, dark),
  ]) {
    testWidgets('Capture the main screens at ${size.width}, dark: $dark', (
      t,
    ) async {
      final store = await setup(t, size);
      // The test font has no figures for the edge of the board.
      store.coordinates = false;
      if (dark) palette = Palette.dark;
      addTearDown(() => palette = Palette.light);
      store.appearance = dark ? 'dark' : 'light';
      final positions = (await t.runAsync(TalPosition.load))!;
      await t.runAsync(() async {
        await (FontLoader('MaterialIcons')
          ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
      });
      final rated =
          store.puzzles.where((p) => (p.rating - 1500).abs() < 120).toList();
      for (var i = 0; i < 40; i++) {
        store.puzzleProgress.record(
          rated[i],
          success: i % 5 != 1,
          assisted: false,
          mode: 'standard',
          firstExposure: true,
          elapsed: const Duration(seconds: 25),
          now: DateTime.now().subtract(
            i < 33
                ? Duration(days: 34 - i, hours: 2)
                : Duration(minutes: 40 - i),
          ),
        );
      }
      final unreviewed =
          operaGame()
            ..result = '1-0'
            ..ending = 'Checkmate';
      store.games = [
        unreviewed,
        for (var i = 0; i < 4; i++) sample()..result = i.isEven ? '1-0' : '0-1',
      ];
      final engines = PictureEngine();
      ChessBoard board() => t.widget<ChessBoard>(find.byType(ChessBoard));
      Future<void> shoot(
        String name,
        Widget home, [
        Future<void> Function()? then,
      ]) async {
        final key = GlobalKey();
        await t.pumpWidget(
          RepaintBoundary(
            key: key,
            child:
                home is TalApp
                    ? home
                    : MaterialApp(
                      debugShowCheckedModeBanner: false,
                      theme: talTheme(),
                      home: home,
                    ),
          ),
        );
        // Images are decoded outside the test clock.
        Future<void> settle() async {
          await t.pumpAndSettle();
          await t.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 120)),
          );
          await t.pumpAndSettle();
        }

        await settle();
        await then?.call();
        await settle();
        expect(t.takeException(), isNull, reason: name);
        await capture(
          t,
          key,
          '$folder/$name-${size.width.toInt()}${dark ? '-dark' : ''}.png',
        );
        await t.pumpWidget(const SizedBox());
        await t.pump(const Duration(seconds: 1));
      }

      await t.runAsync(() async {
        for (final set in [PieceSet.cburnett]) {
          for (final image in set.assets.values) {
            image.resolve(ImageConfiguration.empty);
          }
        }
        await Future<void>.delayed(const Duration(milliseconds: 200));
      });

      await shoot('home', TalApp(store: store, engines: engines));
      store.evaluation = 'always';
      await shoot(
        'game',
        GameScreen(
          store: store,
          engines: engines,
          record: operaGame(plies: 22, clock: true),
        ),
      );
      await shoot(
        'game-over',
        GameScreen(
          store: store,
          engines: engines,
          record: operaGame(plies: 32),
        ),
        () async {
          board().onMove!('d1d8');
          await t.pump(const Duration(seconds: 1));
        },
      );
      await shoot(
        'game-lost',
        GameScreen(
          store: store,
          engines: engines,
          record:
              operaGame(white: false)
                ..result = '1-0'
                ..ending = 'Checkmate',
        ),
      );
      store.evaluation = 'off';
      final reviewed = sample()..result = '1-0';
      await shoot(
        'review',
        AnalysisScreen(store: store, engines: engines, record: reviewed),
        () async {
          await t.tap(find.text('Summary').first);
          await t.pumpAndSettle();
          await t.tap(find.byTooltip('Next key move'));
        },
      );
      await shoot('puzzles', TrainingPage(store: store, engines: engines));
      await shoot(
        'puzzle-board',
        PuzzleScreen(store: store, engines: engines),
        () async => t.pump(const Duration(seconds: 1)),
      );
      final wrongPuzzle = rated[60];
      await shoot(
        'puzzle-wrong',
        PuzzleScreen(store: store, engines: engines, puzzleId: wrongPuzzle.id),
        () async {
          await t.pump(const Duration(seconds: 1));
          final start = wrongPuzzle.start();
          board().onMove!(
            start.legal.firstWhere(
              (m) =>
                  m != wrongPuzzle.moves[1] &&
                  !(start.copy()..play(m)).checkmate,
            ),
          );
          await t.pump(const Duration(milliseconds: 300));
        },
      );
      await shoot(
        'puzzle-dashboard',
        PuzzleDashboard(store: store, engines: engines),
      );
      await shoot(
        'attack',
        TrainingPage(store: store, engines: engines, initialTab: 1),
      );
      await shoot(
        'tal-decision',
        TalDecisionScreen(store: store, engines: engines, positions: positions),
        () async => board().onMove!(positions.first.move),
      );
      await shoot(
        'settings',
        Scaffold(body: SettingsScreen(store: store, engines: engines)),
      );
    });
  }
}
