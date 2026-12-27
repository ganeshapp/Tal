import 'package:dartchess/dartchess.dart';
import 'package:flutter/widgets.dart';
import 'package:fast_immutable_collections/fast_immutable_collections.dart';
import 'models.dart';

const _pieceSetsPath = 'assets/piece_sets';

/// A piece set and its corresponding piece assets.
enum PieceSet {
  cburnett('Colin M.L. Burnett', PieceSet.cburnettAssets),
  merida('Merida', PieceSet.meridaAssets),
  chessnut('Chessnut', PieceSet.chessnutAssets),
  pixel('Pixel', PieceSet.pixelAssets);

  const PieceSet(this.label, this.assets);

  /// The label of this [PieceSet].
  final String label;

  /// The [PieceAssets] for this [PieceSet].
  final PieceAssets assets;

  /// The [PieceAssets] for the 'Colin M.L. Burnett' piece set.
  static const PieceAssets cburnettAssets = IMapConst({
    PieceKind.blackRook: AssetImage('$_pieceSetsPath/cburnett/bR.png', package: 'chessground'),
    PieceKind.blackPawn: AssetImage('$_pieceSetsPath/cburnett/bP.png', package: 'chessground'),
    PieceKind.blackKnight: AssetImage('$_pieceSetsPath/cburnett/bN.png', package: 'chessground'),
    PieceKind.blackBishop: AssetImage('$_pieceSetsPath/cburnett/bB.png', package: 'chessground'),
    PieceKind.blackQueen: AssetImage('$_pieceSetsPath/cburnett/bQ.png', package: 'chessground'),
    PieceKind.blackKing: AssetImage('$_pieceSetsPath/cburnett/bK.png', package: 'chessground'),
    PieceKind.whiteRook: AssetImage('$_pieceSetsPath/cburnett/wR.png', package: 'chessground'),
    PieceKind.whitePawn: AssetImage('$_pieceSetsPath/cburnett/wP.png', package: 'chessground'),
    PieceKind.whiteKnight: AssetImage('$_pieceSetsPath/cburnett/wN.png', package: 'chessground'),
    PieceKind.whiteBishop: AssetImage('$_pieceSetsPath/cburnett/wB.png', package: 'chessground'),
    PieceKind.whiteQueen: AssetImage('$_pieceSetsPath/cburnett/wQ.png', package: 'chessground'),
    PieceKind.whiteKing: AssetImage('$_pieceSetsPath/cburnett/wK.png', package: 'chessground'),
  });

  /// The [PieceAssets] for the 'Chessnut' piece set.
  static const PieceAssets chessnutAssets = IMapConst({
    PieceKind.blackRook: AssetImage('$_pieceSetsPath/chessnut/bR.png', package: 'chessground'),
    PieceKind.blackPawn: AssetImage('$_pieceSetsPath/chessnut/bP.png', package: 'chessground'),
    PieceKind.blackKnight: AssetImage('$_pieceSetsPath/chessnut/bN.png', package: 'chessground'),
    PieceKind.blackBishop: AssetImage('$_pieceSetsPath/chessnut/bB.png', package: 'chessground'),
    PieceKind.blackQueen: AssetImage('$_pieceSetsPath/chessnut/bQ.png', package: 'chessground'),
    PieceKind.blackKing: AssetImage('$_pieceSetsPath/chessnut/bK.png', package: 'chessground'),
    PieceKind.whiteRook: AssetImage('$_pieceSetsPath/chessnut/wR.png', package: 'chessground'),
    PieceKind.whitePawn: AssetImage('$_pieceSetsPath/chessnut/wP.png', package: 'chessground'),
    PieceKind.whiteKnight: AssetImage('$_pieceSetsPath/chessnut/wN.png', package: 'chessground'),
    PieceKind.whiteBishop: AssetImage('$_pieceSetsPath/chessnut/wB.png', package: 'chessground'),
    PieceKind.whiteQueen: AssetImage('$_pieceSetsPath/chessnut/wQ.png', package: 'chessground'),
    PieceKind.whiteKing: AssetImage('$_pieceSetsPath/chessnut/wK.png', package: 'chessground'),
  });

  /// The [PieceAssets] for the 'Merida' piece set.
  static const PieceAssets meridaAssets = IMapConst({
    PieceKind.blackRook: AssetImage('$_pieceSetsPath/merida/bR.png', package: 'chessground'),
    PieceKind.blackPawn: AssetImage('$_pieceSetsPath/merida/bP.png', package: 'chessground'),
    PieceKind.blackKnight: AssetImage('$_pieceSetsPath/merida/bN.png', package: 'chessground'),
    PieceKind.blackBishop: AssetImage('$_pieceSetsPath/merida/bB.png', package: 'chessground'),
    PieceKind.blackQueen: AssetImage('$_pieceSetsPath/merida/bQ.png', package: 'chessground'),
    PieceKind.blackKing: AssetImage('$_pieceSetsPath/merida/bK.png', package: 'chessground'),
    PieceKind.whiteRook: AssetImage('$_pieceSetsPath/merida/wR.png', package: 'chessground'),
    PieceKind.whitePawn: AssetImage('$_pieceSetsPath/merida/wP.png', package: 'chessground'),
    PieceKind.whiteKnight: AssetImage('$_pieceSetsPath/merida/wN.png', package: 'chessground'),
    PieceKind.whiteBishop: AssetImage('$_pieceSetsPath/merida/wB.png', package: 'chessground'),
    PieceKind.whiteQueen: AssetImage('$_pieceSetsPath/merida/wQ.png', package: 'chessground'),
    PieceKind.whiteKing: AssetImage('$_pieceSetsPath/merida/wK.png', package: 'chessground'),
  });

  /// The [PieceAssets] for the 'Pixel' piece set.
  static const PieceAssets pixelAssets = IMapConst({
    PieceKind.blackRook: AssetImage('$_pieceSetsPath/pixel/bR.png', package: 'chessground'),
    PieceKind.blackPawn: AssetImage('$_pieceSetsPath/pixel/bP.png', package: 'chessground'),
    PieceKind.blackKnight: AssetImage('$_pieceSetsPath/pixel/bN.png', package: 'chessground'),
    PieceKind.blackBishop: AssetImage('$_pieceSetsPath/pixel/bB.png', package: 'chessground'),
    PieceKind.blackQueen: AssetImage('$_pieceSetsPath/pixel/bQ.png', package: 'chessground'),
    PieceKind.blackKing: AssetImage('$_pieceSetsPath/pixel/bK.png', package: 'chessground'),
    PieceKind.whiteRook: AssetImage('$_pieceSetsPath/pixel/wR.png', package: 'chessground'),
    PieceKind.whitePawn: AssetImage('$_pieceSetsPath/pixel/wP.png', package: 'chessground'),
    PieceKind.whiteKnight: AssetImage('$_pieceSetsPath/pixel/wN.png', package: 'chessground'),
    PieceKind.whiteBishop: AssetImage('$_pieceSetsPath/pixel/wB.png', package: 'chessground'),
    PieceKind.whiteQueen: AssetImage('$_pieceSetsPath/pixel/wQ.png', package: 'chessground'),
    PieceKind.whiteKing: AssetImage('$_pieceSetsPath/pixel/wK.png', package: 'chessground'),
  });
}
