import 'package:chessground/chessground.dart' as cg;
import 'package:dartchess/dartchess.dart' as d;
import 'package:fast_immutable_collections/fast_immutable_collections.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import '../core/chess.dart';

const _talBoard = cg.ChessboardColorScheme(
  lightSquare: Color(0xFFE9E7D7),
  darkSquare: Color(0xFF86A084),
  background: cg.SolidColorChessboardBackground(
    lightSquare: Color(0xFFE9E7D7),
    darkSquare: Color(0xFF86A084),
  ),
  whiteCoordBackground: cg.SolidColorChessboardBackground(
    lightSquare: Color(0xFFE9E7D7),
    darkSquare: Color(0xFF86A084),
    coordinates: true,
  ),
  blackCoordBackground: cg.SolidColorChessboardBackground(
    lightSquare: Color(0xFFE9E7D7),
    darkSquare: Color(0xFF86A084),
    coordinates: true,
    orientation: d.Side.black,
  ),
  lastMove: cg.HighlightDetails(solidColor: Color(0x80E2C541)),
  selected: cg.HighlightDetails(solidColor: Color(0x70245C3E)),
  validMoves: Color(0x55203A2B),
  validPremoves: Color(0x55203085),
);

const boardThemes = <String, ({String name, cg.ChessboardColorScheme scheme})>{
  'tal': (name: 'Tal', scheme: _talBoard),
  'brown': (name: 'Brown', scheme: cg.ChessboardColorScheme.brown),
  'blue': (name: 'Blue', scheme: cg.ChessboardColorScheme.blue),
  'green': (name: 'Green', scheme: cg.ChessboardColorScheme.green),
  'ic': (name: 'Ice', scheme: cg.ChessboardColorScheme.ic),
  'wood': (name: 'Wood', scheme: cg.ChessboardColorScheme.wood4),
  'marble': (name: 'Marble', scheme: cg.ChessboardColorScheme.blueMarble),
};
final pieceSets = {for (final set in cg.PieceSet.values) set.name: set};

/// The board's look, shared by every board in the app.
class BoardStyle {
  static String theme = 'tal', pieces = 'cburnett';
  static cg.ChessboardColorScheme get scheme =>
      (boardThemes[theme] ?? boardThemes['tal']!).scheme;
  static cg.PieceSet get set => pieceSets[pieces] ?? cg.PieceSet.cburnett;

  /// Decodes the pieces up front, so none of them pops in during a game.
  static Future<void> preload() async {
    final ratio =
        WidgetsBinding
            .instance
            .platformDispatcher
            .implicitView
            ?.devicePixelRatio;
    await Future.wait([
      for (final asset in set.assets.values)
        cg.ChessgroundImages.instance.load(asset, devicePixelRatio: ratio),
    ]);
  }
}

class BoardArrow {
  final String move;
  final Color color;
  const BoardArrow(this.move, [this.color = const Color(0xFF2F7D4F)]);
}

/// A badge in the corner of a square and a wash of the same colour over it.
class BoardMark {
  final String? symbol;
  final Color color;
  final bool wash;
  const BoardMark(this.symbol, this.color, {this.wash = false});
}

d.NormalMove? _move(String? uci) =>
    uci == null || uci.length < 4 ? null : d.NormalMove.fromUci(uci);

class ChessBoard extends StatefulWidget {
  final ChessPosition position;

  /// Optional capture point for the painted board, including its annotations.
  final GlobalKey? captureKey;
  final bool flipped, interactive, coordinates;

  /// The side the person plays, or null when they may move both.
  final bool? playerWhite;
  final String? lastMove, hint, premove;
  final List<BoardArrow> arrows;
  final Map<String, BoardMark> marks;
  final ValueChanged<String>? onMove, onPremove;
  final VoidCallback? onCancelPremove;
  const ChessBoard({
    super.key,
    this.captureKey,
    required this.position,
    this.flipped = false,
    this.interactive = true,
    this.coordinates = true,
    this.lastMove,
    this.hint,
    this.onMove,
    this.playerWhite,
    this.premove,
    this.onPremove,
    this.onCancelPremove,
    this.arrows = const [],
    this.marks = const {},
  });
  @override
  State<ChessBoard> createState() => _ChessBoardState();
}

class _ChessBoardState extends State<ChessBoard> {
  static const cg.ValidMoves _none = IMapConst({});
  d.NormalMove? _promotion;
  cg.ValidMoves _valid = _none;
  String _validFor = '';
  String? _spoken;
  bool _semantics = SemanticsBinding.instance.semanticsEnabled;

  ChessPosition get _pos => widget.position;
  bool get _playersTurn =>
      widget.playerWhite == null || widget.playerWhite == _pos.whiteTurn;
  bool get _canMove =>
      widget.interactive && widget.onMove != null && _playersTurn;
  bool get _canPremove =>
      widget.interactive && widget.onPremove != null && !_playersTurn;

  @override
  void initState() {
    super.initState();
    SemanticsBinding.instance.addSemanticsEnabledListener(_semanticsChanged);
  }

  @override
  void dispose() {
    SemanticsBinding.instance.removeSemanticsEnabledListener(_semanticsChanged);
    super.dispose();
  }

  void _semanticsChanged() {
    if (mounted) {
      setState(() => _semantics = SemanticsBinding.instance.semanticsEnabled);
    }
  }

  void _played(d.Move move) {
    if (move is! d.NormalMove) return;
    final promotes =
        move.promotion == null &&
        _pos.rules.board.pawns.has(move.from) &&
        d.SquareSet.backranks.has(move.to);
    if (promotes) {
      setState(() => _promotion = move);
      return;
    }
    final uci = _pos.canonical(move.uci);
    if (uci != null) widget.onMove?.call(uci);
  }

  void _promoted(d.Role? role) {
    final move = _promotion;
    setState(() => _promotion = null);
    if (move != null && role != null) _played(move.withPromotion(role));
  }

  @override
  Widget build(BuildContext context) {
    final fen = _pos.fen;
    if (_validFor != '$fen $_canMove') {
      _validFor = '$fen $_canMove';
      _valid = _canMove ? d.makeLegalMoves(_pos.rules) : _none;
      _promotion = null;
      _spoken = null;
    }
    final side = _pos.whiteTurn ? cg.PlayerSide.white : cg.PlayerSide.black;
    final cg.PlayerSide player =
        !_canMove && !_canPremove
            ? cg.PlayerSide.none
            : widget.playerWhite == null
            ? side
            : widget.playerWhite!
            ? cg.PlayerSide.white
            : cg.PlayerSide.black;
    final check =
        _pos.inCheck ? _pos.rules.board.kingOf(_pos.rules.turn) : null;
    return LayoutBuilder(
      builder: (context, c) {
        final size = c.biggest.shortestSide;
        final square = size / 8;
        return SizedBox.square(
          dimension: size,
          child: Stack(
            children: [
              // The labelled squares below replace the unnamed piece images.
              ExcludeSemantics(
                child: RepaintBoundary(
                  key: widget.captureKey,
                  child: cg.Chessboard(
                    size: size,
                    orientation: widget.flipped ? d.Side.black : d.Side.white,
                    fen: fen,
                    lastMove: _move(widget.lastMove),
                    settings: cg.ChessboardSettings(
                      colorScheme: BoardStyle.scheme,
                      pieceAssets: BoardStyle.set.assets,
                      enableCoordinates: widget.coordinates,
                      animationDuration: const Duration(milliseconds: 200),
                    ),
                    game: cg.GameData(
                      playerSide: player,
                      sideToMove: _pos.rules.turn,
                      validMoves: _valid,
                      promotionMove: _promotion,
                      onMove: (move, {viaDragAndDrop}) => _played(move),
                      onPromotionSelection: _promoted,
                      isCheck: check != null,
                      premovable:
                          !_canPremove
                              ? null
                              : (
                                premove: _move(widget.premove),
                                onSetPremove: (move) {
                                  if (move == null) {
                                    widget.onCancelPremove?.call();
                                  } else {
                                    widget.onPremove?.call(move.uci);
                                  }
                                },
                              ),
                    ),
                    squareHighlights: IMap({
                      for (final mark in widget.marks.entries)
                        if (mark.value.wash)
                          d.Square.fromName(mark.key): cg.SquareHighlight(
                            details: cg.HighlightDetails(
                              solidColor: mark.value.color.withValues(
                                alpha: .55,
                              ),
                            ),
                          ),
                      if (widget.hint != null)
                        d.Square.fromName(
                          widget.hint!,
                        ): const cg.SquareHighlight(
                          details: cg.HighlightDetails(
                            solidColor: Color(0x9948A860),
                          ),
                        ),
                    }),
                    annotations: IMap({
                      for (final mark in widget.marks.entries)
                        if (mark.value.symbol != null)
                          d.Square.fromName(mark.key): cg.Annotation(
                            symbol: mark.value.symbol!,
                            color: mark.value.color,
                          ),
                    }),
                    shapes: ISet([
                      for (final arrow in widget.arrows)
                        if (_move(arrow.move) case final move?)
                          cg.Arrow(
                            color: arrow.color.withValues(alpha: .75),
                            orig: move.from,
                            dest: move.to,
                            scale: .8,
                          ),
                    ]),
                  ),
                ),
              ),
              if (_semantics) ..._spokenSquares(square),
            ],
          ),
        );
      },
    );
  }

  /// Screen readers get one node per square; choosing two of them plays a move.
  List<Widget> _spokenSquares(double size) {
    final pieces = _pos.pieces;
    return [
      for (final square in d.Square.values)
        Positioned(
          left:
              (widget.flipped ? 7 - square.file.value : square.file.value) *
              size,
          top:
              (widget.flipped ? square.rank.value : 7 - square.rank.value) *
              size,
          width: size,
          height: size,
          child: Semantics(
            container: true,
            label:
                '${square.name} ${pieces[square.name] == null ? 'empty' : pieceLabel(pieces[square.name]!)}',
            selected: _spoken == square.name,
            onTap: _canMove ? () => _choose(square) : null,
            child: const SizedBox.expand(),
          ),
        ),
    ];
  }

  void _choose(d.Square square) {
    final from = _spoken == null ? null : d.Square.fromName(_spoken!);
    if (from != null && (_valid[from]?.contains(square) ?? false)) {
      setState(() => _spoken = null);
      _played(d.NormalMove(from: from, to: square));
    } else {
      setState(() => _spoken = _valid.containsKey(square) ? square.name : null);
    }
  }
}

String pieceName(String p) =>
    const {
      'p': 'pawn',
      'r': 'rook',
      'n': 'knight',
      'b': 'bishop',
      'q': 'queen',
      'k': 'king',
    }[p.toLowerCase()] ??
    p;
String pieceLabel(String p) =>
    '${p == p.toUpperCase() ? 'white' : 'black'} ${pieceName(p)}';

/// One piece from its FEN letter, in the chosen set unless another is given.
class PieceImage extends StatelessWidget {
  final String piece;
  final double size;
  final cg.PieceSet? set;
  const PieceImage({
    super.key,
    required this.piece,
    required this.size,
    this.set,
  });
  @override
  Widget build(BuildContext context) => cg.PieceWidget(
    piece: d.Piece.fromChar(piece)!,
    size: size,
    pieceAssets: (set ?? BoardStyle.set).assets,
  );
}

/// A small static board for menus and lists.
class BoardPreview extends StatelessWidget {
  final String fen;
  final bool flipped;
  final double size;
  final String? lastMove;
  const BoardPreview({
    super.key,
    required this.fen,
    required this.size,
    this.flipped = false,
    this.lastMove,
  });
  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(4),
    child: cg.StaticChessboard(
      size: size,
      orientation: flipped ? d.Side.black : d.Side.white,
      fen: fen,
      lastMove: _move(lastMove),
      colorScheme: BoardStyle.scheme,
      pieceAssets: BoardStyle.set.assets,
    ),
  );
}

/// The pieces one side has more of, as FEN letters of the side that lost them,
/// and the difference in points from White's side.
({List<String> white, List<String> black, int lead}) materialBalance(
  String fen,
) {
  const points = {'q': 9, 'r': 5, 'b': 3, 'n': 3, 'p': 1};
  final counts = <String, int>{};
  for (final p in piecesFromFen(fen).values) {
    counts[p] = (counts[p] ?? 0) + 1;
  }
  final white = <String>[], black = <String>[];
  var lead = 0;
  for (final MapEntry(key: type, value: point) in points.entries) {
    final extra = (counts[type.toUpperCase()] ?? 0) - (counts[type] ?? 0);
    lead += extra * point;
    for (var i = 0; i < extra.abs(); i++) {
      extra > 0 ? white.add(type) : black.add(type.toUpperCase());
    }
  }
  return (white: white, black: black, lead: lead);
}
