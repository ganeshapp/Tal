// Run with the native desktop engines. Keep the actual scores and lines in
// build/validation to check the results on the 16 Tal exercises.
import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:tal/core/engine_native.dart';
import 'package:tal/core/review.dart';
import 'package:tal/core/tal_positions.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'Check the Tal positions and verify the suggested defenses',
    () async {
      final engines = NativeEngines();
      addTearDown(engines.dispose);
      final results = <Map<String, dynamic>>[];
      for (final t in await TalPosition.load()) {
        final game = t.record(rating: 2000);
        final before = await engines.evaluate(game, ply: t.ply, depth: 16);
        final after = await engines.evaluate(game, ply: t.ply + 1, depth: 16);
        final review = await reviewWithDifficulty(
          engines,
          game,
          t.ply,
          before,
          after,
        );
        final trick = review.trick;
        if (trick != null) {
          final post = game.position(t.ply + 1);
          expect(post.legal, contains(trick.defense));
          expect(post.play(trick.trap), isTrue);
          expect(post.play(trick.punish), isTrue);
          expect(trick.rating, 2000);
          expect(trick.risk, greaterThanOrEqualTo(.50));
          expect(trick.cost, greaterThanOrEqualTo(10));
        }
        results.add({'id': t.id, 'san': game.sans[t.ply], ...review.toJson()});
        if (t.id == 'portisch-1965') {
          final reply = await reviewWithDifficulty(
            engines,
            game,
            t.ply + 1,
            after,
            await engines.evaluate(game, ply: t.ply + 2, depth: 16),
          );
          expect(reply.label, 'Best');
          expect(reply.trick, isNull);
        }
      }
      final out = File('build/validation/tal-grades-2000.json');
      out.parent.createSync(recursive: true);
      out.writeAsStringSync(
        const JsonEncoder.withIndent('  ').convert(results),
      );
      expect(results.length, 16);
    },
    timeout: const Timeout(Duration(minutes: 5)),
  );
}
