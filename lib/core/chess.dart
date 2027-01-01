import 'dart:math';
import 'package:dartchess/dartchess.dart' as d;

const initialFen = 'rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1';

/// A position with its repetition history. Moves are UCI strings throughout
/// Tal. Castling is written as the king's two-square move in standard chess
/// and as king takes rook in Chess960, the same as Stockfish.
class ChessPosition {
  d.Position _position;
  final bool chess960;
  final Map<String, int> _seen;
  List<String>? _legal;
  String? _fen;

  ChessPosition({String? fen, this.chess960 = false, int? seed})
    : _position =
          fen == null && !chess960
              ? d.Chess.initial
              : d.Chess.fromSetup(
                d.Setup.parseFen(
                  fen ?? chess960Fen(seed ?? Random().nextInt(960)),
                ),
                ignoreImpossibleCheck: true,
              ),
      _seen = {} {
    _remember();
  }

  ChessPosition._(this._position, this.chess960, this._seen);

  /// An independent copy, including the moves already counted for repetition.
  ChessPosition copy() =>
      ChessPosition._(_position, chess960, Map.of(_seen))
        .._repeated = _repeated;

  void _remember() {
    _legal = null;
    _fen = null;
    _judged = false;
    final key = fen.split(' ').take(4).join(' ');
    _seen[key] = (_seen[key] ?? 0) + 1;
    _repeated = _seen[key]! >= 3;
  }

  bool _repeated = false, _judged = false;
  String? _outcome;

  /// The position without history, for the board.
  d.Position get rules => _position;
  String get fen => _fen ??= _position.fen;
  bool get whiteTurn => _position.turn == d.Side.white;
  bool get inCheck => _position.isCheck;
  bool get checkmate => outcome == 'Checkmate';
  bool get over => outcome != null;
  String? get outcome {
    if (!_judged) {
      _outcome = _judge();
      _judged = true;
    }
    return _outcome;
  }

  String? _judge() =>
      _position.isCheckmate
          ? 'Checkmate'
          : _position.isStalemate
          ? 'Stalemate'
          : _position.isInsufficientMaterial
          ? 'Insufficient material'
          : _repeated
          ? 'Threefold repetition'
          : _position.halfmoves >= 100
          ? 'Fifty-move rule'
          : null;
  String get result =>
      !over
          ? '*'
          : checkmate
          ? (whiteTurn ? '0-1' : '1-0')
          : '1/2-1/2';

  List<String> get legal => _legal ??= List.unmodifiable(_moves());
  Iterable<String> _moves() sync* {
    final king = _position.board.kingOf(_position.turn);
    final pawns = _position.board.pawns;
    for (final entry in _position.legalMoves.entries) {
      final from = entry.key;
      for (final to in entry.value.squares) {
        if (pawns.has(from) && d.SquareSet.backranks.has(to)) {
          for (final piece in const ['q', 'r', 'b', 'n']) {
            yield '${from.name}${to.name}$piece';
          }
        } else if (from == king) {
          yield _kingMove(from, to);
        } else {
          yield '${from.name}${to.name}';
        }
      }
    }
  }

  String _kingMove(d.Square from, d.Square to) {
    final castles = _position.board.bySide(_position.turn).has(to);
    if (!castles || chess960) return '${from.name}${to.name}';
    return '${from.name}${to > from ? 'g' : 'c'}${from.name[1]}';
  }

  /// Tal's spelling of a legal move, or null when the move is not legal.
  String? canonical(String uci) {
    final move = _parse(uci);
    if (move == null) return null;
    if (_position.board.kingOf(_position.turn) == move.from) {
      final normal = _position.normalizeMove(move) as d.NormalMove;
      return _kingMove(normal.from, normal.to);
    }
    return move.uci;
  }

  d.NormalMove? _parse(String uci) {
    if (uci.length < 4) return null;
    try {
      final move = d.NormalMove.fromUci(uci);
      final promotes =
          _position.board.pawns.has(move.from) &&
          d.SquareSet.backranks.has(move.to);
      if (promotes != (move.promotion != null)) return null;
      return _position.isLegal(move) ? move : null;
    } on FormatException {
      return null;
    }
  }

  Map<String, String> get pieces => piecesFromFen(fen);
  String san(String uci) {
    final move = _parse(uci);
    if (move == null) throw FormatException('Illegal move: $uci');
    return _position.makeSan(move).$2;
  }

  bool play(String uci) {
    final move = _parse(uci);
    if (move == null) return false;
    final irreversible =
        _position.board.pawns.has(move.from) ||
        _position.board.occupied.has(move.to);
    _position = _position.playUnchecked(move);
    if (irreversible) _seen.clear();
    _remember();
    return true;
  }
}

/// Start position 0–959 in the usual Chess960 numbering; 518 is standard.
String chess960Fen(int number) {
  final back = List.filled(8, '');
  var n = number % 960;
  back[(n % 4) * 2 + 1] = 'b';
  n ~/= 4;
  back[(n % 4) * 2] = 'b';
  n ~/= 4;
  void place(int empty, String piece) {
    for (var i = 0; i < 8; i++) {
      if (back[i].isEmpty && empty-- == 0) {
        back[i] = piece;
        return;
      }
    }
  }

  place(n % 6, 'q');
  n ~/= 6;
  const knights = [
    [0, 1],
    [0, 2],
    [0, 3],
    [0, 4],
    [1, 2],
    [1, 3],
    [1, 4],
    [2, 3],
    [2, 4],
    [3, 4],
  ];
  // The second index is one lower because the first knight fills a square.
  place(knights[n][0], 'n');
  place(knights[n][1] - 1, 'n');
  for (final piece in const ['r', 'k', 'r']) {
    place(0, piece);
  }
  final black = back.join();
  return '$black/pppppppp/8/8/8/8/PPPPPPPP/${black.toUpperCase()} w KQkq - 0 1';
}

Map<String, String> piecesFromFen(String fen) {
  final pieces = <String, String>{};
  final ranks = fen.split(' ').first.split('/');
  for (var rank = 0; rank < 8; rank++) {
    var file = 0;
    for (final ch in ranks[rank].split('')) {
      final empty = int.tryParse(ch);
      if (empty != null) {
        file += empty;
      } else {
        pieces['${String.fromCharCode(97 + file)}${8 - rank}'] = ch;
        file++;
      }
    }
  }
  return pieces;
}

int material(String fen, {bool? white}) {
  const values = {'p': 100, 'n': 320, 'b': 330, 'r': 500, 'q': 900, 'k': 0};
  var sum = 0;
  for (final p in piecesFromFen(fen).values) {
    final isWhite = p == p.toUpperCase();
    if (white != null) {
      if (white == isWhite) sum += values[p.toLowerCase()]!;
    } else {
      sum += (isWhite ? 1 : -1) * values[p.toLowerCase()]!;
    }
  }
  return sum;
}

double winningChances(int cp) =>
    cp >= 100000
        ? 100
        : cp <= -100000
        ? 0
        : 100 / (1 + exp(-0.00368208 * cp.clamp(-4000, 4000)));

final maiaRatings = List.generate(21, (i) => 600 + i * 100);

// A training estimate on a 0–100 scale. Keep the neutral evaluation bar
// independent of player level. A stronger player converts advantages more
// reliably. This is a transparent approximation, not a fitted Elo model.
double expectedPoints(int cp, int rating) {
  if (cp.abs() >= 100000) return cp > 0 ? 100 : 0;
  final sensitivity = 1 + (rating.clamp(600, 2600) - 1500) / 4000;
  return 100 / (1 + exp(-0.00368208 * sensitivity * cp.clamp(-4000, 4000)));
}

const defaultReviewRating = 2000;
const reviewVersion = 4;
bool supportsMistakeHistory(Object? version) =>
    version == reviewVersion || version == 3 || version == 2;

typedef GreatEvidence = ({String reason, String alternative, double gap});

/// An additional practical annotation. The underlying grade stays visible
/// even when the move costs points against accurate defense.
typedef TrickyEvidence =
    ({
      int rating,
      double risk,
      String defense,
      String trap,
      String punish,
      double cost,
    });

class MoveReview {
  final int ply, beforeCp, afterCp, depth;
  final String played, best, label;
  final double loss;
  final int? beforeMate, afterMate;
  final String? opening;
  final GreatEvidence? great;
  final TrickyEvidence? trick;
  bool matches(String grade) =>
      grade == 'Tricky' ? trick != null : label == grade;
  const MoveReview({
    required this.ply,
    required this.played,
    required this.best,
    required this.label,
    required this.loss,
    required this.beforeCp,
    required this.afterCp,
    required this.depth,
    this.beforeMate,
    this.afterMate,
    this.opening,
    this.great,
    this.trick,
  });
  MoveReview withTrick(TrickyEvidence evidence) => MoveReview(
    ply: ply,
    played: played,
    best: best,
    label: label,
    loss: loss,
    beforeCp: beforeCp,
    afterCp: afterCp,
    depth: depth,
    beforeMate: beforeMate,
    afterMate: afterMate,
    great: great,
    opening: opening,
    trick: evidence,
  );
  Map<String, dynamic> toJson() => {
    'ply': ply,
    'played': played,
    'best': best,
    'label': label,
    'loss': loss,
    'beforeCp': beforeCp,
    'afterCp': afterCp,
    'depth': depth,
    'beforeMate': beforeMate,
    'afterMate': afterMate,
    'opening': opening,
    if (great case final evidence?)
      'great': {
        'reason': evidence.reason,
        'alternative': evidence.alternative,
        'gap': evidence.gap,
      },
    if (trick case final t?)
      'trick': {
        'rating': t.rating,
        'risk': t.risk,
        'defense': t.defense,
        'trap': t.trap,
        'punish': t.punish,
        'cost': t.cost,
      },
  };
  factory MoveReview.fromJson(Map<String, dynamic> j) => MoveReview(
    ply: j['ply'],
    played: j['played'],
    best: j['best'],
    label: j['label'],
    loss: (j['loss'] as num).toDouble(),
    beforeCp: j['beforeCp'],
    afterCp: j['afterCp'],
    depth: j['depth'],
    beforeMate: j['beforeMate'],
    afterMate: j['afterMate'],
    opening: j['opening'],
    great:
        j['great'] == null
            ? null
            : (
              reason: j['great']['reason'] as String,
              alternative: j['great']['alternative'] as String,
              gap: (j['great']['gap'] as num).toDouble(),
            ),
    trick:
        j['trick'] == null
            ? null
            : (
              rating: j['trick']['rating'] as int,
              risk: (j['trick']['risk'] as num).toDouble(),
              defense: j['trick']['defense'] as String,
              trap: j['trick']['trap'] as String,
              punish: j['trick']['punish'] as String,
              cost: (j['trick']['cost'] as num).toDouble(),
            ),
  );
}

String classifyMove({
  required double loss,
  bool? best,
  bool sacrifice = false,
  bool missedWin = false,
}) {
  if (loss > 20) return missedWin ? 'Miss' : 'Blunder';
  if (loss >= 10) return 'Mistake';
  if (loss >= 5) return 'Inaccuracy';
  if (loss < 2 && sacrifice) return 'Brilliant';
  if (best ?? loss == 0) return 'Best';
  if (loss < 2) return 'Excellent';
  return 'Good';
}

class GameRecord {
  final String id, startFen, date, title;
  final int rating;
  int reviewRating;
  int levelFor(bool white) =>
      (white == humanWhite ? reviewRating : rating).clamp(600, 2600);
  final bool humanWhite, chess960;
  String opening;
  final List<String> moves;
  String result;

  /// How the game finished, for example "Checkmate" or "Resignation".
  String ending;

  /// Time control in seconds; a base of 0 means no clock.
  final int clockBase, clockIncrement;

  /// Milliseconds left for the player who made each move.
  final List<int> clocks;
  List<MoveReview> reviews;
  GameRecord({
    required this.id,
    required this.startFen,
    required this.date,
    required this.title,
    this.rating = 1500,
    this.reviewRating = defaultReviewRating,
    this.humanWhite = true,
    this.chess960 = false,
    this.opening = '',
    List<String>? moves,
    this.result = '*',
    this.ending = '',
    this.clockBase = 0,
    this.clockIncrement = 0,
    List<int>? clocks,
    List<MoveReview>? reviews,
  }) : moves = moves ?? [],
       clocks = clocks ?? [],
       reviews = reviews ?? [];

  /// A snapshot for engine work that the running game cannot change.
  GameRecord copy() {
    _ensureCache();
    return GameRecord(
        id: id,
        startFen: startFen,
        date: date,
        title: title,
        rating: rating,
        reviewRating: reviewRating,
        humanWhite: humanWhite,
        chess960: chess960,
        opening: opening,
        moves: List.of(moves),
        result: result,
        ending: ending,
        clockBase: clockBase,
        clockIncrement: clockIncrement,
        clocks: List.of(clocks),
        reviews: List.of(reviews),
      )
      .._cachedMoves.addAll(_cachedMoves)
      .._sans.addAll(_sans)
      .._fens.addAll(_fens)
      .._results.addAll(_results)
      .._cachePosition = _cachePosition!.copy();
  }

  bool get timed => clockBase > 0;
  bool get reviewed => moves.isNotEmpty && reviews.length >= moves.length;
  String get timeControl =>
      timed ? '${clockBase ~/ 60}+$clockIncrement' : 'No clock';

  /// Milliseconds left for a side at the end of the recorded moves.
  int clockFor(bool white) {
    final first = startFen.split(' ')[1] == 'w';
    for (var i = clocks.length - 1; i >= 0; i--) {
      if ((i.isEven == first) == white) return clocks[i];
    }
    return clockBase * 1000;
  }

  ChessPosition position([int? ply]) {
    if (ply == null || ply >= moves.length) {
      _ensureCache();
      return _cachePosition!.copy();
    }
    final pos = ChessPosition(fen: startFen, chess960: chess960);
    for (final move in moves.take(ply)) {
      if (!pos.play(move)) throw FormatException('Invalid saved move: $move');
    }
    return pos;
  }

  final List<String> _cachedMoves = [], _sans = [], _fens = [], _results = [];
  ChessPosition? _cachePosition;
  void _ensureCache() {
    var valid = _cachedMoves.length <= moves.length;
    for (var i = 0; valid && i < _cachedMoves.length; i++) {
      valid = _cachedMoves[i] == moves[i];
    }
    if (!valid) {
      _cachedMoves.clear();
      _sans.clear();
      _fens.clear();
      _results.clear();
      _cachePosition = null;
    }
    if (_cachePosition == null) {
      _cachePosition = ChessPosition(fen: startFen, chess960: chess960);
      _fens.add(startFen);
      _results.add(_cachePosition!.result);
    }
    for (var i = _cachedMoves.length; i < moves.length; i++) {
      _sans.add(_cachePosition!.san(moves[i]));
      _cachePosition!.play(moves[i]);
      _cachedMoves.add(moves[i]);
      _fens.add(_cachePosition!.fen);
      _results.add(_cachePosition!.result);
    }
  }

  List<String> get sans {
    _ensureCache();
    return List.unmodifiable(_sans);
  }

  String fenAt(int ply) {
    _ensureCache();
    return _fens[ply];
  }

  String resultAt(int ply) {
    _ensureCache();
    return _results[ply];
  }

  ChessPosition boardAt(int ply) =>
      ChessPosition(fen: fenAt(ply), chess960: chess960);
  bool whiteAt(int ply) => fenAt(ply).split(' ')[1] == 'w';
  String get botName =>
      title == 'Maia' || title.startsWith('Maia ') ? 'Maia 3 · $rating' : title;
  String get whiteName => humanWhite ? 'You' : botName;
  String get blackName => humanWhite ? botName : 'You';
  String get outcome =>
      result == '*'
          ? 'Unfinished'
          : result == '1/2-1/2'
          ? 'Draw'
          : (result == '1-0') == humanWhite
          ? 'Won'
          : 'Lost';

  String pgn() {
    final fields = startFen.split(' ');
    final offset = fields[1] == 'b' ? 1 : 0, first = int.parse(fields[5]);
    final text = StringBuffer(), names = sans;
    for (var i = 0; i < names.length; i++) {
      final number = first + (i + offset) ~/ 2, white = (i + offset).isEven;
      if (white) {
        text.write('$number. ');
      } else if (i == 0 || clocks.isNotEmpty) {
        text.write('$number... ');
      }
      text.write('${names[i]} ');
      if (i < clocks.length) {
        final s = clocks[i] ~/ 1000;
        text.write(
          '{ [%clk ${s ~/ 3600}:${(s ~/ 60 % 60).toString().padLeft(2, '0')}:${(s % 60).toString().padLeft(2, '0')}] } ',
        );
      }
    }
    final tags = {
      'Event': 'Tal',
      'Site': 'Offline',
      'Date': date.substring(0, 10).replaceAll('-', '.'),
      'White': humanWhite ? 'You' : title,
      'Black': humanWhite ? title : 'You',
      'Result': result,
      if (timed) 'TimeControl': '$clockBase+$clockIncrement',
      if (opening.isNotEmpty) 'Opening': opening,
      if (ending.isNotEmpty) 'Termination': ending,
      if (chess960) 'Variant': 'Chess960',
      if (startFen != initialFen) ...{'SetUp': '1', 'FEN': startFen},
    };
    return '${tags.entries.map((t) => '[${t.key} "${t.value.replaceAll('"', "'")}"]\n').join()}\n$text$result';
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'startFen': startFen,
    'date': date,
    'title': title,
    'rating': rating,
    'reviewRating': reviewRating,
    'humanWhite': humanWhite,
    'chess960': chess960,
    'opening': opening,
    'moves': moves,
    'result': result,
    if (ending.isNotEmpty) 'ending': ending,
    if (timed) ...{
      'clockBase': clockBase,
      'clockIncrement': clockIncrement,
      'clocks': clocks,
    },
    'reviews': reviews.map((r) => r.toJson()).toList(),
    'reviewVersion': reviewVersion,
  };
  factory GameRecord.fromJson(Map<String, dynamic> j) => GameRecord(
    id: j['id'],
    startFen: j['startFen'],
    date: j['date'],
    title: j['title'],
    rating: j['rating'],
    reviewRating: j['reviewRating'] ?? defaultReviewRating,
    humanWhite: j['humanWhite'],
    chess960: j['chess960'],
    opening: j['opening'] ?? '',
    moves: List<String>.from(j['moves']),
    result: j['result'],
    ending: j['ending'] ?? '',
    clockBase: j['clockBase'] ?? 0,
    clockIncrement: j['clockIncrement'] ?? 0,
    clocks: List<int>.from(j['clocks'] ?? const []),
    reviews: [
      if (j['reviewVersion'] == reviewVersion)
        for (final r in j['reviews'] as List? ?? const [])
          MoveReview.fromJson(Map<String, dynamic>.from(r)),
    ],
  );
}
