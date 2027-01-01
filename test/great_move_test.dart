import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart' hide Evaluation;
import 'package:tal/core/chess.dart';
import 'package:tal/core/engine_types.dart';
import 'package:tal/core/openings.dart';
import 'package:tal/core/review.dart';
import 'package:tal/screens/journal.dart';
import 'package:tal/theme.dart';
import 'package:tal/widgets/chess_board.dart';
import 'interaction_test.dart' show ControlledEngine, setup;
import 'review_test.dart' show game, score;

class _Observer extends ControlledEngine {
  _Observer([this.policy]);
  final Map<String, double>? policy;
  final histories = <List<String>>[];
  final ratings = <int?>[];
  final searched = <int>[];
  @override
  Future<Map<String, double>> predict(GameRecord record, {int? rating}) async {
    histories.add(record.moves);
    ratings.add(rating);
    if (policy == null) throw StateError('No model');
    return policy!;
  }

  @override
  Future<Evaluation> evaluate(
    GameRecord record, {
    int? ply,
    int depth = 14,
    int lines = 3,
  }) async {
    if (ply != null) searched.add(ply);
    if (ply == 1) return gap('e3d4', 'g1f1');
    return super.evaluate(record, ply: ply, depth: depth, lines: lines);
  }
}

Evaluation gap(
  String best,
  String alternative, {
  int top = 0,
  int second = -400,
  int depth = 16,
  int secondDepth = 16,
}) => Evaluation([
  EngineLine(cp: top, depth: depth, moves: [best]),
  EngineLine(cp: second, depth: secondDepth, moves: [alternative]),
], best);

GameRecord queenTrade() => game(
  fen: '3q2k1/5ppp/8/8/3Q4/4P3/5PPP/6K1 b - - 0 1',
  moves: ['d8d4', 'e3d4', 'g8f8'],
);

void main() {
  tearDown(() => openingLibrary.load([]));

  test('A queen trade and a checking recapture both stay Best', () async {
    final engine = _Observer({'e3d4': .01, 'g1f1': .99});
    final trade = queenTrade();
    expect(trade.sans.take(2), ['Qxd4', 'exd4']);
    final r = await reviewWithDifficulty(
      engine,
      trade,
      1,
      gap('e3d4', 'g1f1'),
      score(0, 'g8f8'),
    );
    expect(r.label, 'Best');
    expect(r.loss, 0);
    // After ...Rxd4, Bxd4+ both recaptures and gives check.
    final check = game(
      fen: '3r4/6k1/8/8/3R4/2B5/5PPP/6K1 b - - 0 1',
      moves: ['d8d4', 'c3d4'],
    );
    expect(check.sans.last, 'Bxd4+');
    expect(
      (await reviewWithDifficulty(
        engine,
        check,
        1,
        gap('c3d4', 'g1f1'),
        score(0, 'g7f7'),
      )).label,
      'Best',
    );
    expect(engine.histories, isEmpty);
  });

  test(
    'Black recaptures after en passant and promotion are ordinary Best moves',
    () async {
      final engine = _Observer();
      for (final g in [
        game(
          fen: '3r2k1/5ppp/8/3pP3/8/8/5PPP/6K1 w - d6 0 2',
          moves: ['e5d6', 'd8d6'],
        ),
        game(
          fen: '2rr2k1/1P3ppp/8/8/8/8/5PPP/6K1 w - - 0 1',
          moves: ['b7c8q', 'd8c8'],
        ),
      ]) {
        expect(g.sans.first, contains('x'));
        final r = await reviewWithDifficulty(
          engine,
          g,
          1,
          gap(g.moves.last, 'g8f8', second: 450),
          score(0, 'g1f1'),
        );
        expect(r.label, 'Best');
      }
      expect(engine.histories, isEmpty);
    },
  );

  test(
    'A critical move is Great regardless of how popular Maia thinks it is',
    () async {
      final g = game(moves: ['e2e4', 'c7c5', 'g1f3']);
      final before = gap('c7c5', 'e7e5', second: 400);
      final engine = _Observer({'c7c5': .98, 'e7e5': .02});
      final r = await reviewWithDifficulty(
        engine,
        g,
        1,
        before,
        score(0, 'g1f3'),
      );
      expect(r.label, 'Great');
      expect(r.great!.reason, 'Only good move');
      expect(r.great!.gap, closeTo(31.35, .1));
      expect(r.great!.alternative, 'e7e5');
      expect(engine.histories, isEmpty);
      expect(g.moves, ['e2e4', 'c7c5', 'g1f3']);
      expect(
        MoveReview.fromJson(jsonDecode(jsonEncode(r.toJson()))).great,
        r.great,
      );
    },
  );

  test(
    'A critical move needs consistent, deep evidence and a viable result',
    () async {
      final engine = _Observer({'e2e4': .02, 'd2d4': .98});
      final g = game(moves: ['e2e4']);
      final strong = gap('e2e4', 'd2d4');
      final stable = score(0, 'e7e5');
      for (final (before, after) in [
        (gap('e2e4', 'd2d4', second: -60), stable),
        (gap('e2e4', 'd2d4', secondDepth: 15), stable),
        (gap('e2e4', 'd2d4', depth: 15, secondDepth: 15), stable),
        (gap('e2e4', 'e2e4'), stable),
        (gap('e2e4', 'a1a5'), stable),
        (strong, gap('e7e5', 'c7c5', depth: 12)),
        (strong, score(-300, 'e7e5')),
        (gap('e2e4', 'd2d4', top: -240, second: -900), score(-240, 'e7e5')),
      ]) {
        expect(
          (await reviewWithDifficulty(engine, g, 0, before, after)).label,
          'Best',
        );
      }
      openingLibrary.load(
        [],
        book: {
          initialFen.split(' ').take(3).join(' '): ['e2e4'],
        },
      );
      expect(
        (await reviewWithDifficulty(engine, g, 0, strong, stable)).label,
        'Book',
      );
      expect(engine.histories, isEmpty);
    },
  );

  test(
    'Winning chances and saves use the position before the opponent erred',
    () {
      final g = game(moves: ['e2e4', 'c7c5']);
      MoveReview reply(int prior, int now, int second) {
        g.reviews = [
          reviewMove(g, 0, score(prior, 'd2d4'), score(now, 'c7c5')),
        ];
        return reviewMove(
          g,
          1,
          gap('c7c5', 'e7e5', top: now, second: second),
          score(now, 'g1f3'),
        );
      }

      expect(reply(300, 0, 150).great!.reason, 'Saved the position');
      expect(reply(0, 0, 150).label, 'Best');
      expect(reply(0, -320, -145).great!.reason, 'Seized a winning chance');
      expect(reply(-320, -320, -145).label, 'Best');
      expect(
        reply(0, -1000, -300).label,
        'Best',
        reason: 'Another move wins too',
      );
    },
  );

  test('Simply taking a loose queen is Best, even with a huge gap', () {
    final g = game(
      fen: '6k1/5ppp/8/8/3q4/4P3/5PPP/6K1 w - - 0 1',
      moves: ['e3d4'],
    );
    expect(
      reviewMove(g, 0, gap('e3d4', 'g1f1'), score(0, 'g8f8')).label,
      'Best',
    );
  });

  testWidgets(
    'Opening a v3 review refreshes old grades and shares adjacent searches',
    (t) async {
      final store = await setup(t, const Size(390, 844));
      final trade = queenTrade();
      final saved = trade.toJson();
      saved['reviewVersion'] = 3;
      saved['reviews'] = [
        for (var i = 0; i < 3; i++)
          MoveReview(
            ply: i,
            played: trade.moves[i],
            best: trade.moves[i],
            label: i == 1 ? 'Great' : 'Good',
            loss: 0,
            beforeCp: 0,
            afterCp: 0,
            depth: 16,
          ).toJson(),
      ];
      final g = GameRecord.fromJson(saved);
      expect(g.reviews, isEmpty);
      final engine = _Observer();
      await t.pumpWidget(
        MaterialApp(
          theme: talTheme(),
          home: AnalysisScreen(store: store, engines: engine, record: g),
        ),
      );
      await t.pumpAndSettle();
      expect(engine.searched, [0, 1, 2, 3]);
      expect(g.reviews[1].label, 'Best');
      expect(g.reviews.map((r) => r.ply), [0, 1, 2]);
      expect(GameRecord.fromJson(g.toJson()).reviewed, isTrue);
      await t.tap(find.text('Summary'));
      await t.pumpAndSettle();
      await t.scrollUntilVisible(
        find.textContaining('Great'),
        80,
        scrollable: find.descendant(
          of: find.byType(ListView).last,
          matching: find.byType(Scrollable),
        ),
      );
      final row =
          find
              .ancestor(
                of: find.textContaining('Great'),
                matching: find.byType(Row),
              )
              .first;
      final counts = find.descendant(
        of: row,
        matching: find.byType(TextButton),
      );
      expect(t.widgetList<TextButton>(counts).map((b) => b.onPressed), [
        null,
        null,
      ]);
      await t.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'Great shows the reason and opens the runner-up as a separate line',
    (t) async {
      final store = await setup(t, const Size(360, 640));
      final g = game(moves: ['e2e4']);
      g.reviews.add(
        const MoveReview(
          ply: 0,
          played: 'e2e4',
          best: 'e2e4',
          label: 'Great',
          loss: 0,
          beforeCp: 0,
          afterCp: 0,
          depth: 16,
          great: (reason: 'Only good move', alternative: 'd2d4', gap: 31.35),
        ),
      );
      await t.pumpWidget(
        MaterialApp(
          theme: talTheme(),
          home: AnalysisScreen(store: store, engines: _Observer(), record: g),
        ),
      );
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('Next (→)'));
      await t.pumpAndSettle();
      expect(find.textContaining('Only good move'), findsOneWidget);
      await t.tap(find.textContaining('d4  −31 pts'));
      await t.pumpAndSettle();
      expect(
        t.widget<ChessBoard>(find.byType(ChessBoard)).position.fen,
        (ChessPosition()..play('d2d4')).fen,
      );
      expect(g.moves, ['e2e4']);
      expect(g.reviews.single.label, 'Great');
      await t.tap(find.text('Game'));
      await t.pumpAndSettle();
      expect(
        t.widget<ChessBoard>(find.byType(ChessBoard)).position.fen,
        g.fenAt(1),
      );
      expect(find.textContaining('Only good move'), findsOneWidget);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
    },
  );
}
