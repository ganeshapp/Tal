import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart' hide Evaluation;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tal/core/chess.dart';
import 'package:tal/core/engine_types.dart';
import 'package:tal/core/openings.dart';
import 'package:tal/core/review.dart';
import 'package:tal/core/storage.dart';
import 'package:tal/core/store.dart';
import 'package:tal/core/tal_positions.dart';
import 'package:tal/screens/journal.dart';
import 'package:tal/theme.dart';
import 'package:tal/widgets/chess_board.dart';
import 'interaction_test.dart' show ControlledEngine, setup;
import 'review_test.dart' show game, score;

TalPosition position(String id) {
  final data =
      jsonDecode(File('assets/data/tal_positions.json').readAsStringSync())
          as List;
  return TalPosition.fromJson(data.firstWhere((j) => j['id'] == id));
}

class Probe extends ControlledEngine {
  final Map<String, double> chances;
  final List<GameRecord> histories = [];
  final List<int?> ratings = [];
  final List<String> searches = [];
  Evaluation? followup;
  Probe(this.chances, {this.followup});
  @override
  Future<Map<String, double>> predict(GameRecord g, {int? rating}) async {
    histories.add(g);
    ratings.add(rating);
    if (chances.isEmpty) throw StateError('Model unavailable');
    return chances;
  }

  @override
  Future<Evaluation> evaluate(
    GameRecord record, {
    int? ply,
    int depth = 14,
    int lines = 3,
  }) async {
    searches.add(record.moves.last);
    if (followup == null) throw StateError('Search unavailable');
    return followup!;
  }
}

const afterQueen = Evaluation([
  EngineLine(cp: 300, depth: 16, moves: ['a2a1', 'c1d2']),
  EngineLine(cp: 340, depth: 16, moves: ['d8e7', 'f7e7']),
  EngineLine(cp: 100000, depth: 16, moves: ['f8f7', 'd1d8']),
], 'a2a1');

void main() {
  final tal = position('smyslov-1959');
  final bilek = position('bilek-1967');
  tearDown(() => openingLibrary.load([]));

  test(
    'Player level defaults to 2000 and the opponent uses its own game level',
    () async {
      SharedPreferences.setMockInitialValues({});
      final s = MemoryStorage();
      final store = AppStore(s);
      expect(store.reviewRating, 2000);
      final g = tal.record(rating: 1300);
      expect(g.levelFor(true), 2000);
      expect(g.levelFor(false), 1300);
      store.reviewRating = 2200;
      await store.save();
      final restored = await AppStore.load(storage: s);
      expect(restored.reviewRating, 2200);
      expect(restored.rating, 1500);
      expect(expectedPoints(200, 2000), greaterThan(expectedPoints(200, 1100)));
      expect(
        expectedPoints(-200, 2000) + expectedPoints(200, 2000),
        closeTo(100, .0001),
      );
      expect(expectedPoints(100000, 600), 100);
      expect(expectedPoints(-100000, 2600), 0);
      expect(classifyMove(loss: 0, best: false), 'Excellent');
      expect(classifyMove(loss: 1.99), 'Excellent');
      expect(classifyMove(loss: 2), 'Good');
    },
  );

  test(
    'A queen offer can be both Great and Tricky. Only the defender gets modeled',
    () async {
      final g = tal.record(rating: 2100);
      final engine = Probe({'f8f7': .71, 'a2a1': .29});
      final r = await reviewWithDifficulty(
        engine,
        g,
        tal.ply,
        const Evaluation([
          EngineLine(cp: 300, depth: 16, moves: ['h5f7']),
          EngineLine(cp: 50, depth: 16, moves: ['h5e5']),
        ], 'h5f7'),
        afterQueen,
      );
      expect(r.matches('Great'), isTrue);
      expect(r.matches('Tricky'), isTrue);
      expect(r.trick!.risk, .71);
      expect(r.trick!.defense, 'a2a1');
      expect(r.trick!.trap, 'f8f7');
      expect(r.trick!.punish, 'd1d8');
      expect(r.trick!.cost, greaterThan(10));
      expect(engine.ratings, [2100]);
      expect(engine.histories.single.moves, g.moves.take(tal.ply + 1));
      expect(engine.searches, isEmpty);
      expect(g.moves.length, greaterThan(tal.ply + 1));
      final saved = MoveReview.fromJson(jsonDecode(jsonEncode(r.toJson())));
      expect(saved.trick, r.trick);
      expect(saved.great, r.great);
    },
  );

  test(
    'Tricky does not mask an inaccuracy, and a mistake never qualifies',
    () async {
      final g = tal.record(rating: 2000);
      final engine = Probe({'f8f7': .5, 'a2a1': .5});
      final r = await reviewWithDifficulty(
        engine,
        g,
        tal.ply,
        score(400, 'h5e5'),
        afterQueen,
      );
      expect(r.label, 'Inaccuracy');
      expect(r.loss, inInclusiveRange(5, 10));
      expect(r.trick!.risk, .5);
      final bad = await reviewWithDifficulty(
        engine,
        g,
        tal.ply,
        score(800, 'h5e5'),
        afterQueen,
      );
      expect(bad.trick, isNull);
      expect(bad.label, 'Mistake');
      expect(engine.histories, hasLength(1));
    },
  );

  test(
    'White defender uses the player level, both verified errors count, signs reverse',
    () async {
      final g = GameRecord(
        id: 'b',
        startFen: initialFen,
        date: '1967',
        title: 'Maia',
        humanWhite: true,
        rating: 1700,
        moves: bilek.moves,
      );
      final engine = Probe({'e7d6': .34, 'b2c3': .28, 'e1e4': .38});
      final r = await reviewWithDifficulty(
        engine,
        g,
        bilek.ply,
        score(-215, 'd4c3'),
        const Evaluation([
          EngineLine(cp: -220, depth: 16, moves: ['e1e4']),
          EngineLine(cp: -500, depth: 16, moves: ['b2c3', 'b6f2']),
          EngineLine(cp: -600, depth: 16, moves: ['e7d6', 'b6f2']),
        ], 'e1e4'),
      );
      expect(r.trick!.risk, closeTo(.62, .0001));
      expect(r.trick!.trap, 'e7d6');
      expect(r.trick!.rating, 2000);
      expect(engine.ratings, [2000]);
    },
  );

  test(
    'Replies outside MultiPV require their own verified continuation',
    () async {
      final g = tal.record(rating: 2000);
      final after = score(300, 'a2a1');
      final before = score(295, 'h5f7');
      for (final line in [
        null,
        score(325, 'd1d8'),
        score(100000, 'a1a8'),
        const Evaluation([
          EngineLine(cp: 100000, depth: 5, moves: ['d1d8']),
        ], 'd1d8'),
      ]) {
        final engine = Probe({'f8f7': .8, 'a2a1': .2}, followup: line);
        final r = await reviewWithDifficulty(engine, g, tal.ply, before, after);
        expect(r.trick, isNull);
        expect(engine.searches, ['f8f7']);
      }
      final engine = Probe({
        'f8f7': .8,
        'a2a1': .2,
      }, followup: score(100000, 'd1d8'));
      final r = await reviewWithDifficulty(engine, g, tal.ply, before, after);
      expect(r.trick!.punish, 'd1d8');
      expect(engine.searches, ['f8f7']);
      expect(engine.histories.single.moves.last, 'h5f7');
    },
  );

  test(
    'Obvious replies, unavailable predictions and illegal probability mass get no tag',
    () async {
      for (final engine in [
        Probe({'f8f7': .49, 'a2a1': .51}),
        Probe({}),
        Probe({'f8f7': .6, 'a1a8': .4}),
        Probe({'f8f7': double.nan}),
        Probe({'f8f7': .6}),
      ]) {
        final r = await reviewWithDifficulty(
          engine,
          tal.record(),
          tal.ply,
          score(300, 'h5f7'),
          afterQueen,
        );
        expect(r.trick, isNull);
        expect(r.label, 'Best');
        expect(engine.searches, isEmpty);
      }
    },
  );

  test(
    'A quiet move, a book move, a decided game or a cancelled review skips Maia',
    () async {
      final engine = Probe({});
      final g = tal.record();
      final simple = game(moves: ['e2e4']);
      await reviewWithDifficulty(
        engine,
        simple,
        0,
        score(10, 'e2e4'),
        score(0, 'e7e5'),
      );
      await reviewWithDifficulty(
        engine,
        g,
        tal.ply,
        score(1000, 'h5f7'),
        score(1000, 'a2a1'),
      );
      await reviewWithDifficulty(
        engine,
        g,
        tal.ply,
        score(300, 'h5f7'),
        afterQueen,
        cancelled: () => true,
      );
      openingLibrary.load(
        [],
        book: {
          g.fenAt(tal.ply).split(' ').take(3).join(' '): ['h5f7'],
        },
      );
      final r = await reviewWithDifficulty(
        engine,
        g,
        tal.ply,
        score(300, 'h5f7'),
        afterQueen,
      );
      expect(r.label, 'Book');
      expect(engine.histories, isEmpty);
    },
  );

  for (final size in [const Size(360, 640), const Size(800, 390)]) {
    testWidgets(
      'Compare the actual defense and the trap, then return on $size',
      (t) async {
        final store = await setup(t, size);
        final g = tal.record(plies: tal.ply + 2, rating: 2000);
        final origin = tal.ply + 1;
        final initial = g.moves.toList();
        final grade = await reviewWithDifficulty(
          Probe({'f8f7': .71, 'a2a1': .29}),
          g,
          tal.ply,
          score(300, 'h5f7'),
          afterQueen,
        );
        for (var i = 0; i < g.moves.length; i++) {
          g.reviews.add(
            i == tal.ply
                ? grade
                : MoveReview(
                  ply: i,
                  played: g.moves[i],
                  best: g.moves[i],
                  label: 'Best',
                  loss: 0,
                  beforeCp: 0,
                  afterCp: 0,
                  depth: 16,
                ),
          );
        }
        await t.pumpWidget(
          MaterialApp(
            theme: talTheme(),
            home: AnalysisScreen(
              store: store,
              engines: ControlledEngine(),
              record: g,
            ),
          ),
        );
        await t.pumpAndSettle();
        await t.tap(find.text('Summary'));
        await t.pumpAndSettle();
        final label = find.textContaining('Tricky');
        await t.scrollUntilVisible(
          label,
          80,
          scrollable: find.descendant(
            of: find.byType(ListView).last,
            matching: find.byType(Scrollable),
          ),
        );
        await t.pumpAndSettle();
        final row = find.ancestor(of: label, matching: find.byType(Row)).first;
        await t.tap(find.descendant(of: row, matching: find.text('1')));
        await t.pumpAndSettle();
        expect(find.text('White · Tricky'), findsOneWidget);
        expect(find.textContaining('71% risk'), findsOneWidget);
        String fen() =>
            t.widget<ChessBoard>(find.byType(ChessBoard)).position.fen;
        expect(fen(), g.fenAt(origin));
        for (final choice in ['trap', 'punish', 'defense']) {
          await t.tap(find.text('Replies'));
          await t.pumpAndSettle();
          final action = find.byKey(ValueKey('reply-$choice'));
          await t.ensureVisible(action);
          await t.pumpAndSettle();
          await t.tap(action);
          await t.pumpAndSettle();
          final line = g.position(origin)
            ..play(choice == 'defense' ? 'a2a1' : 'f8f7');
          if (choice == 'punish') line.play('d1d8');
          expect(fen(), line.fen);
          await t.tap(find.text('Game'));
          await t.pumpAndSettle();
          expect(fen(), g.fenAt(origin));
          await t.tap(find.byTooltip('Next (→)'));
          await t.pumpAndSettle();
          expect(fen(), g.fenAt(origin + 1));
          await t.tap(find.byTooltip('Previous (←)'));
          await t.pumpAndSettle();
          expect(fen(), g.fenAt(origin));
          expect(g.moves, initial);
          expect(t.takeException(), isNull);
        }
        await t.pumpWidget(const SizedBox());
      },
    );
  }
}
