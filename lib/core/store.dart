import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'chess.dart';
import 'puzzles.dart';
import 'openings.dart';
import 'storage.dart';
export 'puzzles.dart';

class Mistake {
  final String id, fen, best, played;
  final bool chess960;
  DateTime due;
  int stage;
  Mistake({
    required this.id,
    required this.fen,
    required this.best,
    required this.played,
    required this.due,
    this.stage = 0,
    this.chess960 = false,
  });
  void answer(bool correct, DateTime now) {
    if (correct) {
      stage = (stage + 1).clamp(1, 6);
    } else {
      stage = 0;
    }
    const days = [1, 3, 7, 14, 30, 60, 90];
    due = now.add(Duration(days: days[stage]));
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'fen': fen,
    'best': best,
    'played': played,
    'due': due.toIso8601String(),
    'stage': stage,
    'chess960': chess960,
  };
  factory Mistake.fromJson(Map<String, dynamic> j) => Mistake(
    id: j['id'],
    fen: j['fen'],
    best: j['best'],
    played: j['played'],
    due: DateTime.parse(j['due']),
    stage: j['stage'],
    chess960: j['chess960'] ?? false,
  );
}

/// What a restored backup added to this device.
typedef RestoreSummary = ({int games, int attempts, int mistakes});

class AppStore extends ChangeNotifier {
  final Storage storage;
  List<GameRecord> games = [];
  List<Mistake> mistakes = [];
  Set<String> solved = {};
  List<Puzzle> puzzles = [];
  PuzzleProgress puzzleProgress = PuzzleProgress();
  GameRecord? active;
  String evaluation = 'off';
  bool naturalDelay = true,
      coordinates = true,
      haptics = true,
      premoves = true,
      sounds = true;
  int rating = 1500;
  int reviewRating = defaultReviewRating;

  /// 'system', 'light' or 'dark'.
  String appearance = 'system';
  String boardTheme = 'tal', pieceSet = 'cburnett';

  /// Last chosen time control, as "minutes+increment"; empty for no clock.
  String clock = '';

  /// Tal's decisions already seen, and whether the move was found.
  final Map<String, bool> decisions = {};
  String? storageError;

  /// The last text written for each record, to skip records that are unchanged.
  final Map<String, String> _saved = {};
  final Map<String, String?> _queued = {};
  Future<void>? _writing;
  AppStore(this.storage);

  static Future<AppStore> load({Storage? storage}) async {
    final store = AppStore(storage ?? await openStorage());
    await store._read();
    final data =
        jsonDecode(await rootBundle.loadString('assets/data/puzzles.json'))
            as List;
    store.puzzles =
        data.map((p) => Puzzle.fromJson(Map<String, dynamic>.from(p))).toList();
    openingLibrary.load(
      jsonDecode(await rootBundle.loadString('assets/data/openings.json'))
          as List,
      book:
          jsonDecode(
                await rootBundle.loadString('assets/data/opening_book.json'),
              )
              as Map<String, dynamic>,
    );
    return store;
  }

  Future<void> _read() async {
    final records = await storage.readAll();
    if (!records.containsKey('settings')) {
      if (await _migrate() || records.isEmpty) return;
    }
    var damaged = 0;
    Future<void> open(String name, void Function(dynamic json) read) async {
      final raw = records[name];
      if (raw == null) return;
      try {
        read(jsonDecode(raw));
        _saved[name] = raw;
      } catch (_) {
        damaged++;
        await storage.quarantine(name, raw);
      }
    }

    var reviewed = true;
    await open('settings', (j) {
      reviewed = supportsMistakeHistory(j['reviewVersion']);
      _readSettings(j);
    });
    await open('active', (j) {
      final game = GameRecord.fromJson(j)..position();
      active = game;
    });
    await open('puzzles', (j) {
      puzzleProgress = PuzzleProgress.fromJson(j);
      solved = Set<String>.from(j['solved'] ?? const []);
    });
    final months =
        records.keys.where((k) => k.startsWith('attempts/')).toList()..sort();
    for (final name in months) {
      await open(name, (j) {
        puzzleProgress.attempts.addAll([
          for (final a in j as List) PuzzleAttempt.fromJson(a),
        ]);
      });
    }
    await open('mistakes', (j) {
      if (reviewed) mistakes = [for (final m in j as List) Mistake.fromJson(m)];
    });
    for (final name in records.keys.where((k) => k.startsWith('games/'))) {
      await open(name, (j) => games.add(GameRecord.fromJson(j)));
    }
    games.sort((a, b) => b.date.compareTo(a.date));
    for (final game in games) {
      _signatures[game.id] = _signature(game);
    }
    if (damaged > 0) {
      storageError =
          '$damaged saved ${damaged == 1 ? 'item' : 'items'} could not be read and ${damaged == 1 ? 'was' : 'were'} set aside in a recovery folder. Everything else is here.';
    } else {
      // The single-record library from Tal 0.3 is kept until the new files
      // have been read back successfully once.
      final prefs = await SharedPreferences.getInstance();
      if (prefs.containsKey('tal.v2')) await prefs.remove('tal.v2');
    }
  }

  /// Moves the Tal 0.3 library into separate records. An interrupted move
  /// starts again from the original on the next launch.
  Future<bool> _migrate() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('tal.v2');
    if (raw == null) return false;
    try {
      _readSnapshot(jsonDecode(raw));
      await save();
      return true;
    } catch (_) {
      storageError =
          'Saved data could not be read. The original has been kept in a recovery copy.';
      await prefs.setString('tal.recovery', raw);
      return false;
    }
  }

  void _readSettings(Map<String, dynamic> j) {
    evaluation = j['evaluation'] ?? 'off';
    naturalDelay = j['naturalDelay'] ?? true;
    coordinates = j['coordinates'] ?? true;
    haptics = j['haptics'] ?? true;
    premoves = j['premoves'] ?? true;
    sounds = j['sounds'] ?? true;
    rating = j['rating'] ?? 1500;
    reviewRating =
        maiaRatings.contains(j['reviewRating'])
            ? j['reviewRating']
            : defaultReviewRating;
    appearance = j['appearance'] ?? 'system';
    boardTheme = j['boardTheme'] ?? 'tal';
    pieceSet = j['pieceSet'] ?? 'cburnett';
    clock = j['clock'] ?? '';
    decisions.addAll(Map<String, bool>.from(j['decisions'] ?? const {}));
  }

  Map<String, dynamic> _settings() => {
    'version': 3,
    'reviewVersion': reviewVersion,
    'evaluation': evaluation,
    'naturalDelay': naturalDelay,
    'coordinates': coordinates,
    'haptics': haptics,
    'premoves': premoves,
    'sounds': sounds,
    'rating': rating,
    'reviewRating': reviewRating,
    'appearance': appearance,
    'boardTheme': boardTheme,
    'pieceSet': pieceSet,
    'clock': clock,
    'decisions': decisions,
  };

  /// Tal 0.3's single record and today's backup files share this layout.
  void _readSnapshot(Map<String, dynamic> j) {
    final read = _Snapshot(j);
    games = read.games;
    mistakes = read.mistakes;
    solved = read.solved;
    active = read.active;
    puzzleProgress = read.progress ?? puzzleProgress;
    _readSettings(j);
  }

  /// Everything on this device as one readable file.
  String backup() => jsonEncode({
    'app': 'tal',
    ..._settings(),
    'exported': DateTime.now().toIso8601String(),
    'puzzleProgress': {
      ...puzzleProgress.toJson(),
      'attempts': [for (final a in puzzleProgress.attempts) a.toJson()],
    },
    'games': [for (final g in games) g.toJson()],
    'mistakes': [for (final m in mistakes) m.toJson()],
    'solved': solved.toList(),
    'active': active?.toJson(),
  });

  /// Adds a backup to this device. Nothing already here is removed, so the same
  /// file can also carry games between a phone and a Mac.
  Future<RestoreSummary> restore(String raw) async {
    final dynamic json = jsonDecode(raw);
    if (json is! Map<String, dynamic> || json['games'] is! List) {
      throw const FormatException('This is not a Tal backup.');
    }
    // Read all of it before changing anything here.
    final other = _Snapshot(json);
    final known = {for (final g in games) g.id: g};
    var added = 0;
    for (final game in other.games) {
      final mine = known[game.id];
      if (mine == null && game.id != active?.id) {
        games.add(game);
        added++;
      } else if (mine != null && game.reviews.length > mine.reviews.length) {
        mine.reviews = game.reviews;
        mine.reviewRating = game.reviewRating;
      }
    }
    games.sort((a, b) => b.date.compareTo(a.date));
    final ids = {for (final m in mistakes) m.id};
    final fresh = other.mistakes.where((m) => ids.add(m.id)).toList();
    mistakes.addAll(fresh);
    solved.addAll(other.solved);
    for (final d
        in Map<String, bool>.from(json['decisions'] ?? const {}).entries) {
      decisions[d.key] = d.value || (decisions[d.key] ?? false);
    }
    final attempts =
        other.progress == null ? 0 : puzzleProgress.merge(other.progress!);
    if (active == null &&
        other.active != null &&
        !games.any((g) => g.id == other.active!.id)) {
      active = other.active;
    }
    await save();
    return (games: added, attempts: attempts, mistakes: fresh.length);
  }

  List<Mistake> get due =>
      mistakes.where((m) => !m.due.isAfter(DateTime.now())).toList()
        ..sort((a, b) => a.due.compareTo(b.due));

  /// The latest finished game that still needs its review, if any.
  GameRecord? get unreviewed {
    final last = games.where((g) => g.result != '*').firstOrNull;
    return last == null || last.reviewed || last.moves.length < 10
        ? null
        : last;
  }

  final Map<String, String> _signatures = {};
  String _signature(GameRecord g) =>
      '${g.moves.length}|${g.result}|${g.ending}|${g.reviews.length}|${g.reviewRating}|${g.opening}|${g.moves.lastOrNull}';
  int _attemptsSaved = -1;
  static String _gameFile(String id) =>
      'games/${id.replaceAll(RegExp('[^A-Za-z0-9_-]'), '_')}';

  /// Queues whatever changed since the last call. During a game that is one
  /// small record: the game being played.
  Future<void> save() {
    void put(String name, Object? json) {
      final text = json == null ? null : jsonEncode(json);
      if (_saved[name] == text) return;
      if (text == null) {
        _saved.remove(name);
      } else {
        _saved[name] = text;
      }
      _queued[name] = text;
    }

    put('active', active?.toJson());
    put('mistakes', [for (final m in mistakes) m.toJson()]);
    put('puzzles', {...puzzleProgress.toJson(), 'solved': solved.toList()});
    final attempts = puzzleProgress.attempts;
    if (attempts.length != _attemptsSaved) {
      final months = <String, List<PuzzleAttempt>>{};
      for (final a in attempts) {
        (months['attempts/${a.date.toIso8601String().substring(0, 7)}'] ??= [])
            .add(a);
      }
      for (final month in months.entries) {
        put(month.key, [for (final a in month.value) a.toJson()]);
      }
      _attemptsSaved = attempts.length;
    }
    final present = <String>{};
    for (final game in games) {
      present.add(game.id);
      final signature = _signature(game);
      if (_signatures[game.id] == signature) continue;
      _signatures[game.id] = signature;
      put(_gameFile(game.id), game.toJson());
    }
    for (final id in _signatures.keys.toList()) {
      if (present.contains(id)) continue;
      _signatures.remove(id);
      put(_gameFile(id), null);
    }
    // Last, because its presence tells the next launch that a move from the
    // Tal 0.3 library was completed.
    put('settings', _settings());
    notifyListeners();
    if (_queued.isEmpty) return _writing ?? Future.value();
    return _writing ??= _drain();
  }

  Future<void> _drain() async {
    try {
      while (_queued.isNotEmpty) {
        final name = _queued.keys.first, text = _queued.remove(name);
        if (text == null) {
          await storage.delete(name);
        } else {
          await storage.write(name, text);
        }
      }
      if (storageError?.startsWith('Could not save') == true) {
        storageError = null;
        notifyListeners();
      }
    } catch (_) {
      // Forget what was written so that the next save tries everything again.
      _queued.clear();
      _saved.clear();
      _signatures.clear();
      _attemptsSaved = -1;
      storageError =
          'Could not save your progress. Keep the app open and free some device storage.';
      notifyListeners();
    } finally {
      _writing = null;
    }
  }

  void archive(GameRecord record) {
    if (record.opening.isEmpty) {
      record.opening = openingLibrary.identify(record);
    }
    games.removeWhere((g) => g.id == record.id);
    games.insert(0, record);
    if (active?.id == record.id) active = null;
    save();
  }

  void addMistake(GameRecord game, MoveReview review) {
    final pos = game.position(review.ply);
    if (pos.whiteTurn != game.humanWhite ||
        review.label == 'Book' ||
        review.loss <= 20 ||
        review.best.isEmpty) {
      return;
    }
    final id = '${game.id}:${review.ply}';
    if (mistakes.any((m) => m.id == id)) return;
    mistakes.add(
      Mistake(
        id: id,
        fen: pos.fen,
        best: review.best,
        played: review.played,
        chess960: game.chess960,
        due: DateTime.now().add(const Duration(days: 1)),
      ),
    );
  }
}

class _Snapshot {
  final List<GameRecord> games;
  final List<Mistake> mistakes;
  final Set<String> solved;
  final GameRecord? active;
  final PuzzleProgress? progress;
  _Snapshot(Map<String, dynamic> j)
    : games = [for (final g in j['games'] as List) GameRecord.fromJson(g)],
      mistakes = [
        if (supportsMistakeHistory(j['reviewVersion']))
          for (final m in j['mistakes'] as List? ?? const [])
            Mistake.fromJson(m),
      ],
      solved = Set<String>.from(j['solved'] ?? const []),
      active =
          j['active'] == null
              ? null
              : (GameRecord.fromJson(j['active'])..position()),
      progress =
          j['puzzleProgress'] == null
              ? null
              : PuzzleProgress.fromJson(j['puzzleProgress']);
}
