import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tal/core/chess.dart';
import 'package:tal/core/storage.dart';
import 'package:tal/core/storage_io.dart';
import 'package:tal/core/store.dart';

GameRecord finished(int i, {int reviews = 0}) => GameRecord(
  id: 'g$i',
  startFen: initialFen,
  date: '2026-11-${(i % 28 + 1).toString().padLeft(2, '0')}T10:00:00',
  title: 'Maia 1500',
  moves: ['e2e4', 'e7e5', 'g1f3', 'b8c6'],
  result: '1-0',
  reviews: [
    for (var p = 0; p < reviews; p++)
      MoveReview(
        ply: p,
        played: 'e2e4',
        best: 'e2e4',
        label: 'Best',
        loss: 0,
        beforeCp: 0,
        afterCp: 0,
        depth: 16,
      ),
  ],
);

/// The one big record that Tal 0.3 kept in the preferences.
String oldLibrary({int games = 3}) {
  final progress = PuzzleProgress();
  final puzzle = Puzzle(
    id: 'p1',
    fen: initialFen,
    moves: const ['e2e4', 'e7e5'],
    themes: const ['fork'],
    rating: 1500,
  );
  progress.record(
    puzzle,
    success: true,
    assisted: false,
    mode: 'standard',
    firstExposure: true,
    elapsed: const Duration(seconds: 9),
  );
  return jsonEncode({
    'version': 2,
    'reviewVersion': reviewVersion,
    'evaluation': 'always',
    'rating': 1700,
    'haptics': false,
    'puzzleProgress': {
      ...progress.toJson(),
      'attempts': [for (final a in progress.attempts) a.toJson()],
    },
    'games': [for (var i = 0; i < games; i++) finished(i).toJson()],
    'mistakes': [
      Mistake(
        id: 'g0:2',
        fen: initialFen,
        best: 'e2e4',
        played: 'a2a3',
        due: DateTime(2026, 11, 20),
      ).toJson(),
    ],
    'solved': ['p1'],
    'active':
        GameRecord(
          id: 'now',
          startFen: initialFen,
          date: '2026-11-16',
          title: 'Maia 1700',
          moves: ['d2d4'],
        ).toJson(),
  });
}

class FailingStorage extends MemoryStorage {
  int allowed;
  FailingStorage(this.allowed);
  @override
  Future<void> write(String name, String value) async {
    if (allowed-- <= 0) throw const FileSystemException('disk full');
    await super.write(name, value);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  void expectLibrary(AppStore store) {
    expect(store.games.map((g) => g.id).toSet(), {'g0', 'g1', 'g2'});
    expect(store.mistakes.single.id, 'g0:2');
    expect(store.solved, {'p1'});
    expect(store.active!.moves, ['d2d4']);
    expect(store.rating, 1700);
    expect(store.evaluation, 'always');
    expect(store.haptics, false);
    expect(store.puzzleProgress.attempts.single.id, 'p1');
    expect(store.puzzleProgress.rating.count, 1);
  }

  test('The Tal 0.3 library moves over and survives the next launch', () async {
    SharedPreferences.setMockInitialValues({'tal.v2': oldLibrary()});
    final storage = MemoryStorage();
    expectLibrary(await AppStore.load(storage: storage));
    expect(storage.records.keys, contains('games/g1'));
    // The original stays until the new files have been read back once.
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.containsKey('tal.v2'), isTrue);
    expectLibrary(await AppStore.load(storage: storage));
    expect(prefs.containsKey('tal.v2'), isFalse);
    expectLibrary(await AppStore.load(storage: storage));
  });

  test(
    'The grading upgrade keeps scheduled mistakes on disk and in backups',
    () async {
      final backup = jsonDecode(oldLibrary()) as Map<String, dynamic>;
      backup['reviewVersion'] = 2;
      final storage = MemoryStorage();
      storage.records['settings'] = jsonEncode({'reviewVersion': 2});
      storage.records['mistakes'] = jsonEncode(backup['mistakes']);
      final fromDisk = await AppStore.load(storage: storage);
      final restored = await AppStore.load(storage: MemoryStorage());
      await restored.restore(jsonEncode(backup));
      for (final store in [fromDisk, restored]) {
        expect(store.mistakes.single.id, 'g0:2');
        expect(store.mistakes.single.due, DateTime(2026, 11, 20));
      }
    },
  );

  test('A move over that is interrupted starts again', () async {
    for (final writes in [0, 1, 3, 6]) {
      SharedPreferences.setMockInitialValues({'tal.v2': oldLibrary()});
      final storage = FailingStorage(writes);
      final first = await AppStore.load(storage: storage);
      expect(first.storageError, contains('Could not save'));
      expect(storage.records.containsKey('settings'), isFalse);
      storage.allowed = 1000;
      expectLibrary(await AppStore.load(storage: storage));
    }
  });

  test('An unreadable old library is kept, not overwritten', () async {
    SharedPreferences.setMockInitialValues({'tal.v2': '{broken'});
    final store = await AppStore.load(storage: MemoryStorage());
    expect(store.storageError, contains('recovery'));
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('tal.recovery'), '{broken');
  });

  test('A move in the current game writes only that game', () async {
    final storage = MemoryStorage();
    final store = await AppStore.load(storage: storage);
    store.games = [for (var i = 0; i < 300; i++) finished(i, reviews: 4)];
    store.active = GameRecord(
      id: 'now',
      startFen: initialFen,
      date: '2026-11-16',
      title: 'Maia',
    );
    await store.save();
    storage.writes.clear();
    store.active!.moves.add('e2e4');
    await store.save();
    expect(storage.writes, ['active']);
    storage.writes.clear();
    await store.save();
    expect(storage.writes, isEmpty);
    store.archive(store.active!);
    await store.save();
    expect(storage.writes, ['games/now']);
    expect(storage.records.containsKey('active'), isFalse);
  });

  test('One damaged file does not cost the others', () async {
    final storage = MemoryStorage();
    final store = await AppStore.load(storage: storage);
    store.games = [finished(0), finished(1), finished(2)];
    await store.save();
    storage.records['games/g1'] = '{"id":"g1","mov';
    final next = await AppStore.load(storage: storage);
    expect(next.games.map((g) => g.id), ['g2', 'g0']);
    expect(next.storageError, contains('1 saved item'));
    expect(storage.quarantined.keys, ['games/g1']);
  });

  test('A backup restores on an empty device and never removes', () async {
    SharedPreferences.setMockInitialValues({'tal.v2': oldLibrary()});
    final from = await AppStore.load(storage: MemoryStorage());
    from.decisions['smyslov-1959'] = true;
    final file = from.backup();

    SharedPreferences.setMockInitialValues({});
    final empty = await AppStore.load(storage: MemoryStorage());
    expect(await empty.restore(file), (games: 3, attempts: 1, mistakes: 1));
    expect(empty.games.length, 3);
    expect(empty.puzzleProgress.rating.count, 1);
    expect(empty.decisions, {'smyslov-1959': true});

    final other = await AppStore.load(storage: MemoryStorage());
    other
      ..games = [finished(9)]
      ..decisions['smyslov-1959'] = false;
    await other.restore(file);
    expect(other.games.map((g) => g.id).toSet(), {'g0', 'g1', 'g2', 'g9'});
    expect(other.decisions['smyslov-1959'], true);
    // The same file again adds nothing.
    expect(await other.restore(file), (games: 0, attempts: 0, mistakes: 0));
    expect(() => other.restore('{"hello":1}'), throwsFormatException);
    expect(() => other.restore('not json'), throwsFormatException);
    expect(other.games.length, 4);
  });

  test('Files are written whole and read back', () async {
    final folder = await Directory.systemTemp.createTemp('tal-storage-test');
    addTearDown(() => folder.delete(recursive: true));
    final storage = FileStorage(Directory('${folder.path}/library'));
    expect(await storage.readAll(), isEmpty);
    final store = await AppStore.load(storage: storage);
    store.games = [finished(0, reviews: 4), finished(1)];
    await store.save();
    // Left over from a write that was cut off.
    await File('${folder.path}/library/games/g1.json.part').writeAsString('{');
    final next = await AppStore.load(storage: storage);
    expect(next.games.map((g) => g.id), ['g1', 'g0']);
    expect(next.games.last.reviews.length, 4);
    await File('${folder.path}/library/games/g0.json').writeAsString('{');
    await AppStore.load(storage: storage);
    final aside = Directory('${folder.path}/library/recovery').listSync();
    expect(aside.length, 1);
    expect((await AppStore.load(storage: storage)).games.single.id, 'g1');
  });
}
