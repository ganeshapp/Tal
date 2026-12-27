# chessground 9.0.0, reduced for Tal

Copied from https://pub.dev/packages/chessground/versions/9.0.0
(https://github.com/lichess-org/flutter-chessground), GPL-3.0; see LICENSE.

Tal changes:

- Only artwork with a licence that allows redistribution in Tal is included:
  the cburnett, merida, chessnut and pixel piece sets and the wood4 and
  blue-marble boards. `piece_set.dart`, `board_color_scheme.dart` and the
  asset list in `pubspec.yaml` are reduced to match.
- `widgets/board.dart`: a selected or held piece is released when it is
  captured or when the board jumps to an unrelated position.
- `StaticChessboard` defaults to the cburnett pieces.

| Artwork | Author | Licence |
| --- | --- | --- |
| cburnett | Colin M.L. Burnett | GPL-2.0-or-later |
| merida | Armando Hernandez Marroquin | GPL-2.0-or-later |
| chessnut | Alexis Luengas | Apache-2.0, see licenses/ |
| pixel | therealqtpi | AGPL-3.0-or-later |
| wood4, blue-marble boards | the lila authors and pirouetti | AGPL-3.0-or-later |

Artwork licences follow https://github.com/lichess-org/lila/blob/master/COPYING.md.
