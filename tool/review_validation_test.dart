// Native review verification with Stockfish and Maia. Run with TAL_ENGINE_DIR
// and TAL_ORT_LIBRARY set as for the native desktop tests.
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart' hide Evaluation;
import 'package:tal/core/chess.dart';
import 'package:tal/core/engine_native.dart';
import 'package:tal/core/engine_types.dart';
import 'package:tal/core/review.dart';
import 'package:tal/core/tal_positions.dart';
import 'package:tal/screens/journal.dart';
import 'package:tal/theme.dart';
import 'package:tal/widgets/chess_board.dart';
import '../test/interaction_test.dart' show setup;
import '../test/review_layout_test.dart' show longGame;
import 'render_assets_test.dart' show capture;

class CachedAnalysis extends EngineService {
  final Map<String, Evaluation> cache;
  CachedAnalysis(this.cache);
  @override
  bool get nativeSupported => true;
  @override
  Future<Evaluation> evaluate(
    GameRecord record, {
    int? ply,
    int depth = 14,
    int lines = 3,
  }) async => cache[record.fenAt(ply ?? record.moves.length)]!;
  @override
  Future<String> choose(GameRecord record) =>
      throw UnsupportedError('Review fixture');
  @override
  Future<void> dispose() async {}
}

void main() {
  testWidgets(
    'Actual engine grading and phone review screenshots',
    (t) async {
      final store = await setup(t, const Size(390, 844));
      // Widget tests can settle before the piece bitmaps finish decoding.
      await t.pumpWidget(const MaterialApp(home: SizedBox()));
      final context = t.element(find.byType(ScaffoldMessenger));
      await t.runAsync(() async {
        await Future.wait([
          for (final piece in BoardStyle.set.assets.values)
            precacheImage(piece, context),
        ]);
        await (FontLoader('Inter')
          ..addFont(rootBundle.load('assets/fonts/Inter.ttf'))).load();
        // The board draws coordinates in Roboto, which widget tests replace
        // with square glyphs. Use the SDK font when available.
        final roboto = File(
          '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts/Roboto-Bold.ttf',
        );
        await (FontLoader('Roboto')..addFont(
          roboto.existsSync()
              ? roboto.readAsBytes().then((b) => ByteData.sublistView(b))
              : rootBundle.load('assets/fonts/Inter.ttf'),
        )).load();
        await (FontLoader('MaterialIcons')
          ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
      });
      final native = NativeEngines();
      final example = (await t.runAsync(
        TalPosition.load,
      ))!.firstWhere((p) => p.id == 'smyslov-1959');
      final start = example.ply - 8;
      final study = GameRecord(
        id: 'tricky',
        date: '1959',
        title: 'Maia',
        rating: 2000,
        startFen: example.record().fenAt(start),
        moves: example.moves.sublist(start, example.ply + 2),
      );
      final records = [
        GameRecord(
          id: 'reported-h3',
          date: '2026-11-17',
          title: 'Maia',
          rating: 1900,
          startFen:
              'r2qk1nr/pppnbpp1/3pp3/7p/3PP1b1/2P2N2/PP2BPPP/RNBQ1RK1 w kq - 2 7',
          moves: ['h2h3'],
        ),
        GameRecord(
          id: 'reported-castling',
          date: '2026-11-17',
          title: 'Maia',
          rating: 1900,
          startFen:
              'r2qkbnr/pppn1pp1/3pp3/7p/3PP1b1/2P2N2/PP2BPPP/RNBQK2R w KQkq - 0 6',
          moves: ['e1g1'],
        ),
        GameRecord(
          id: 'ponziani',
          date: '2026-11-17',
          title: 'Maia',
          rating: 1900,
          startFen: initialFen,
          moves: ['e2e4', 'e7e5', 'g1f3', 'b8c6', 'c2c3'],
        ),
        GameRecord(
          id: 'queen-trade',
          date: '2026-11-17',
          title: 'Maia',
          startFen: '3q2k1/5ppp/8/8/3Q4/4P3/5PPP/6K1 b - - 0 1',
          moves: ['d8d4', 'e3d4'],
        ),
        study,
        longGame()..reviews.clear(),
      ];
      final cache = <String, Evaluation>{};
      final results = <Map<String, Object?>>[];
      await t.runAsync(() async {
        try {
          for (final game in records) {
            for (var ply = 0; ply <= game.moves.length; ply++) {
              cache[game.fenAt(ply)] ??= await native.evaluate(
                game,
                ply: ply,
                depth: 16,
              );
              if (ply > 0) {
                game.reviews.add(
                  await reviewWithDifficulty(
                    native,
                    game,
                    ply - 1,
                    cache[game.fenAt(ply - 1)]!,
                    cache[game.fenAt(ply)]!,
                  ),
                );
              }
            }
            results.add({
              'id': game.id,
              'reviews': game.reviews.map((r) => r.toJson()).toList(),
            });
          }
        } finally {
          await native.dispose();
        }
        final out = File('build/validation/review-results.json');
        out.parent.createSync(recursive: true);
        out.writeAsStringSync(
          const JsonEncoder.withIndent('  ').convert(results),
        );
      });
      expect(records[0].reviews.single.label, isNot('Brilliant'));
      expect(records[1].reviews.single.label, isNot('Brilliant'));
      expect(records[2].reviews.last.label, 'Book');
      expect(records[3].reviews.last.label, 'Best');
      expect(records[3].reviews.last.trick, isNull);
      final trick = study.reviews[8].trick;
      if (trick != null) {
        expect(trick.rating, 2000);
        expect(trick.defense, 'a2a1');
        expect(trick.trap, 'f8f7');
        expect(trick.punish, 'd1d8');
      }
      expect(records.last.reviews.last.label, 'Best'); // Rd8#
      final engine = CachedAnalysis(cache);
      for (final size in [
        const Size(390, 844),
        const Size(360, 640),
        const Size(800, 390),
        const Size(1280, 800),
      ]) {
        t.view.physicalSize = size;
        t.view.padding = const FakeViewPadding(top: 24, bottom: 24);
        for (final game in [records[2], records[3], study, records.last]) {
          final key = GlobalKey();
          await t.pumpWidget(
            RepaintBoundary(
              key: key,
              child: MaterialApp(
                debugShowCheckedModeBanner: false,
                theme: talTheme(),
                home: AnalysisScreen(
                  store: store,
                  engines: engine,
                  record: game,
                ),
              ),
            ),
          );
          await t.pumpAndSettle();
          for (
            var i = 0;
            i < game.moves.length && i < (game == study ? 9 : 18);
            i++
          ) {
            await t.tap(find.byTooltip('Next (→)'));
            await t.pumpAndSettle();
          }
          expect(t.takeException(), isNull);
          await capture(
            t,
            key,
            'build/validation/${game.id}-${size.width.toInt()}.png',
            ratio: 2,
          );
          if (game == study && trick != null) {
            await t.tap(find.text('Replies'));
            await t.pumpAndSettle();
            expect(find.text('Best defense'), findsOneWidget);
            expect(t.takeException(), isNull);
            await capture(
              t,
              key,
              'build/validation/replies-${size.width.toInt()}.png',
              ratio: 2,
            );
          }
          if (size.width == 390 && game == records.last) {
            await t.tap(find.text('Summary'));
            await t.pumpAndSettle();
            final great = game.reviews.where(
              (r) => r.label == 'Great' && game.whiteAt(r.ply),
            );
            final label = find.textContaining('Great');
            await t.scrollUntilVisible(
              label,
              110,
              scrollable: find.descendant(
                of: find.byType(ListView).last,
                matching: find.byType(Scrollable),
              ),
            );
            await t.pumpAndSettle();
            final row =
                find.ancestor(of: label, matching: find.byType(Row)).first;
            final white =
                find
                    .descendant(of: row, matching: find.byType(TextButton))
                    .first;
            expect(
              find.descendant(
                of: white,
                matching: find.text('${great.length}'),
              ),
              findsOneWidget,
            );
            expect(
              t.widget<TextButton>(white).onPressed != null,
              great.isNotEmpty,
            );
            await capture(t, key, 'build/validation/summary-390.png', ratio: 2);
            // A fresh search can move a borderline score across the threshold.
            final example = File('build/validation/great-move-390.png');
            if (example.existsSync()) example.deleteSync();
            if (great.isNotEmpty) {
              await t.tap(white);
              await t.pumpAndSettle();
              expect(great.first.great, isNotNull);
              expect(t.takeException(), isNull);
              await capture(t, key, example.path, ratio: 2);
            }
          }
          await t.pumpWidget(const SizedBox());
          await t.pumpAndSettle();
        }
      }
      t.view.resetPadding();
    },
    timeout: const Timeout(Duration(minutes: 5)),
  );
}
