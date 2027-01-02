# Tal

Tal is an offline chess trainer with a long-term goal: **help you develop attacking, creative chess inspired by Mikhail Tal**. Learn to see sacrifices, seize the initiative, calculate imaginative continuations, and create difficult practical problems for a human opponent.

The current release has human-like bots, game review, opening practice and adaptive puzzles, and a first set of attacking exercises built on Tal's own games. The roadmap below marks what is done and what is still planned.

No accounts, social features, ads, telemetry, or runtime model downloads. Built with Flutter; Android and Apple Silicon macOS are the tested targets.

## Download

Get the installers from the [latest release](https://github.com/ganeshapp/Tal/releases/latest). The Mac DMG supports Apple Silicon and macOS 12+; the Android APK supports ARM64 devices on Android 7+. Both include the engines and training data and work offline after installation.

### Updating Tal

Install 0.4.3 manually once if you have an older version. Then use **Settings → Check for updates** whenever you want to check GitHub for a newer stable release. There are no startup or background checks. GitHub receives a request with the Tal version, without games, puzzle history or settings.

You can read the changes and see the download size before deciding. Tal checks the downloaded file’s size and SHA-256 against the release before handing it to the operating system.

- **Android** — If prompted, allow installs from Tal and return to the app. Tap **Download and update**, then confirm the update in Android. Tal checks that the APK matches its app ID, release version and installed signing certificate and has a higher build number. Keep the existing app installed to retain your games.
- **macOS** — Choose **Download DMG** and a save location. Open the disk image from Finder, quit Tal and drag the new app into Applications.

## Roadmap: learn to play with imagination

The final goal is an offline trainer for **attacking and creative chess in the spirit of Mikhail Tal**. Success should mean that you notice possibilities, build attacks and make purposeful practical decisions over the board. Matching an engine's first choice is only one piece of feedback.

- [x] Build the foundation: offline human-like opponents, reliable boards, explorable analysis, opening practice, adaptive puzzles and local progress.
- [x] **Study Tal's decisions.** 16 moments from his games: choose a move, then compare it with his, with Stockfish's verdict and with how often people miss the defense. More positions and deeper explanations are still to come.
- [ ] **Generate attacking candidates.** Ask for several plausible moves before revealing analysis. Train forcing moves, quiet attacking moves, exchange sacrifices, clearance and defensive-resource spotting.
- [x] **Practice sacrifices against humans' likely replies.** The Attack lab gives you a position with a sacrifice in it and Maia defends at your level. Revisiting positions where the attack ran out of momentum is still planned.
- [ ] **Review creative decisions in context.** The review can already show how hard a position is to defend for people of a given rating. Still planned: compare objective soundness, compensation, practical defensive difficulty and the idea behind a move. Credit a well-founded attacking idea without pretending that an unsound move is objectively winning.
- [ ] **Build an attacking repertoire.** Train openings and resulting middlegames that create active pieces, imbalances and opportunities for initiative, with plans and typical sacrifices alongside move sequences.
- [ ] **Measure useful progress.** Track candidate generation, calculation, recognition of attacking patterns and conversion of initiative. Use playtesting to refine these measures rather than reduce creativity to a single score.

The design principle is to **develop creativity**: encourage exploration and justified risk, retain honest engine analysis as a reference, and keep the experience useful for daily offline practice. These are planned directions, without promised release dates.

## Play and review

- **Maia 3 23M**, one skill-conditioned transformer, selectable from 600 through 2600 in steps of 100. Both Elo inputs receive the selected rating, as in the official UCI interface. Legal moves are sampled from the model policy at temperature 1. These are model conditioning levels, not independently measured account ratings.
- **Stockfish 18** analyzes positions using three principal variations, two threads and a 64 MB hash. Standard games use Maia; Chess960 uses explicitly labelled Stockfish limited-strength play. No weak practice engine is presented as Maia.
- The board is Lichess's own Flutter board: on a phone it fills the width, a dragged piece grows and lifts above your finger, and the target square is ringed. Tap or drag, premoves, promotion selection, takebacks, board rotation, game history, PGN copying and persistent sessions.
- Maia usually answers in under a second and a half, faster when the reply is obvious or its clock is short. Sounds for moves, captures and results, with optional vibration on Android.
- Games can be played with a clock, from 3+2 to 30+0, or without one. The evaluation bar is a thin strip above the board.
- The end of a game is announced on the board with the result and the reason, and leads to the review. There is deliberately no rematch button.
- Light and dark appearance, seven boards and four piece sets.
- Review opens immediately. **Pressure** estimates how many people of a rating would go wrong in a position: Maia predicts the replies and Stockfish judges each of them. The board and current move feedback remain visible while browsing moves. The phone layout reserves space for multiple move rows, puts the graph in Summary, and offers a smaller-board toggle for more moves. Navigate with the scrollable move table, graph, keyboard arrows, autoplay or key-move buttons. Category filters show matching rows, with the opponent’s reply retained for context. Inspect both players' move categories, click engine variations, show best/alternative/threat arrows, and explore branches without modifying the played game.
- **Tricky (!?)** highlights moves that are difficult to defend in practice. In Summary, tap either side’s Tricky count, select a move and choose **Replies** to explore a tempting mistake, the tactical response or the best defense. The original move grade stays visible.
- In **Review → ⋮**, choose **Save board as PNG** for the position on screen, including the board orientation, highlights and analysis arrows. **Save game as PGN** saves the entire played game, even when exploring a variation. The copy icon puts the same game on the clipboard.
- Games can be filtered by your color, result, bot rating and opening family. Position-based opening detection recognizes transpositions.
- 22 suggested lines plus a searchable catalogue of 3,865 named openings, with either color: rehearse or start a game from the opening. Six endgame/conversion drills. A local spaced-repetition queue for analyzed blunders.

## Puzzle training

The bundled CC0 Lichess pack covers ratings 400–3199; its exact count, theme coverage, quality filters and SHA-256 are in `assets/data/puzzles_manifest.json`.

- Local Glicko-2 rating, initialized at 1500 with RD 350. One first attempt is one rating period; puzzle ratings remain fixed. Ratings are provisional while there are fewer than 20 rated attempts or RD exceeds 110. This is a local progression measure, not a synchronized Lichess rating.
- Mixed or themed queues, targeted within 100 points of your current rating plus an offset of −200, −100, 0, +100 or +200. Empty ranges are reported explicitly instead of silently substituting very easy puzzles.
- A wrong move is marked on the board and taken back. The session strip shows a tick or cross and the rating change of every puzzle.
- A wrong move, hint or revealed answer records one failed attempt. Continuing afterward cannot add a second rating change. Previously exposed puzzles are unrated. Every move of the solution must be solved; alternate immediate checkmates are accepted.
- A dashboard with puzzles played, share solved, total rating change, best rating, time spent and a rating graph; per-theme ratings, a radar chart with gaps for unplayed themes, strengths/improvement lists, date filters and replayable attempt history.
- Storm runs of three or five minutes and untimed Streak. Both start around 600, increasing the target by 75 per solved puzzle. Storm penalizes wrong moves by five seconds; Streak ends on the first error. Separate Storm duration records. These modes are unrated.

## Build and test

Tested with Flutter 3.29.3 / Dart 3.7.2, Python 3.11+, Java 17, Android SDK 36, NDK 28.2.13676358 and CMake 3.22.1. Android minimum API 24; ARM64 is the current release ABI.

```sh
python3 tool/fetch_build_assets.py
flutter pub get
flutter analyze
flutter test
flutter test integration_test/engine_test.dart -d <android-device>
flutter test integration_test/board_test.dart -d <android-device>
flutter build apk --release --target-platform android-arm64 --split-per-abi
```

Run `tool/fetch_build_assets.py` once after cloning. It verifies and restores the exact model, Stockfish networks and native ONNX libraries from the pinned GitHub release (the unchanged build assets are reused from 0.3.0); these large files are kept out of Git history. The installers already contain them. To build without network access, download the build-assets archive separately and pass it with `--archive /path/to/Tal-0.3.0-build-assets.tar.gz`.

The macOS package needs Apple command-line tools, the Flutter macOS engine artifacts, CMake and Ninja. The build script assembles the Flutter release and a minimal native host without requiring the Xcode IDE. Set `FLUTTER_BIN`, `CMAKE_BIN` and `NINJA_BIN` if they are not on PATH:

```sh
tool/build_macos.sh
python3 tool/package_dmg.py
```

These create `build/distribution/Tal.app` and `build/Tal-0.4.3-arm64.dmg` for **Apple Silicon, macOS 12+**. The local test package is ad-hoc signed, not notarized. Android releases use a personal key; run `tool/setup_android_signing.sh` once to create it and configure Gradle.

For the updater, increment both the public version and build number in `pubspec.yaml` and match `appVersion` in `lib/core/updates.dart`. Publish stable tags as `vX.Y.Z` with `Tal-X.Y.Z-android-arm64.apk` and `Tal-X.Y.Z-arm64.dmg`. The updater uses the SHA-256 digest GitHub supplies for each uploaded asset.

Versions up to 0.3.1 were signed with a debug key. `cd android && ./gradlew signUpdate` signs the finished APK with the release key plus the old key's permission to replace it (`build/app/outputs/flutter-apk/tal-update.apk`), so it installs over an existing copy on Android 9 and later and keeps its games. Publish that file, not `app-arm64-v8a-release.apk`. Keep `--split-per-abi`: it adds 2000 to the version code, as in every earlier release, and Android refuses an update with a lower code.

On macOS, actual model parity and native engine tests can be enabled with:

```sh
TAL_ORT_LIBRARY="$PWD/third_party/onnxruntime/macos/libonnxruntime.1.15.1.dylib" \
TAL_ENGINE_DIR="$PWD/build/mac_engines" flutter test
flutter test tool/review_screenshots_test.dart
```

Tests cover chess rules, all Chess960 starts, every bundled puzzle solution, legal opening lines, the reported Qxb7# regression, score perspective, move/drag/premove interactions, takeback cancellation, review navigation/branches, responsive layouts, Glickman's published rating example, puzzle selection and assistance, timers, clocks, storage and migration from 0.3.1, Tal's games and native engines. The Android integration test exercises Maia at eight conditioning levels and Stockfish MultiPV/mate/concurrent operation. See [the 0.4.0 build report](docs/build-report-0.4.0.json) for the final artifact checks.

## Model provenance and conversion

Maia 3 source and checkpoint revisions are pinned in `assets/data/maia3_manifest.json`. The unquantized policy-only ONNX model is approximately 90 MB. `tool/export_maia3.py` exports the original checkpoint and compares 25 positions/rating combinations against PyTorch; `test/maia3_test.dart` verifies the Dart encoding and shipped native ONNX Runtime against the same fixtures. No training or runtime server is needed.

To reproduce the export, obtain the pinned checkpoint as `build/maia3-23m.pt`, install `tool/maia3-requirements.txt` in a separate Python environment, and run `tool/export_maia3.py`. The converted model is already bundled. `tool/curate_puzzles.py` streams the official CC0 puzzle export, validates every move and selects the rating-balanced pack. `tool/fetch_assets.py` handles fonts. `tool/fetch_openings.py` bundles the pinned CC0 Lichess opening catalogue.

## Analysis semantics and limits

In **Settings → Game review**, your level defaults to **2000**. The bot uses its selected level. Changing your review level leaves the bot and your puzzle rating alone. When you open a game from an earlier release or change levels, Tal reanalyzes it locally and keeps your scheduled mistake practice. You can navigate the game during the search.

### Move quality

The graph and evaluation bar keep White’s perspective. For grading, Tal converts the engine evaluation into a 0–100 expected score for the mover. The curve uses `100 / (1 + exp(-0.00368208 × cp × sensitivity))` where `sensitivity = 1 + (level - 1500) / 4000` for levels 600–2600. This is an approximate training scale. It assumes stronger players convert an advantage more consistently. It has no calibration against player results or a commercial site's scores. Mate scores are exact and draws score 50.

Tal uses the played move’s line from the same search when available, otherwise the score after the move. Search drift never penalizes the engine's first choice. **Best** is the first choice. Other moves losing under 2 points are **Excellent**, 2 to under 5 **Good**, 5 to under 10 **Inaccuracy**, 10 through 20 **Mistake** and above 20 **Blunder**. Losing more than 20 points from at least 80 to below 60 is a **Miss**. Checkmate takes priority. **Book** recognizes known opening moves, including transpositions, and keeps the actual evaluation visible.

**Great** and **Brilliant** require depth 16 before and after the decision. Immediate recaptures and positions with fewer than three legal moves are excluded. Maia has no vote in either award.

- **Great** recognizes a critical first choice. The next-best move must score at least 18 points worse and fall below 70. A save or a conversion after an opponent’s error can qualify with a gap of 10. Tal compares the position before that error, the current search and the follow-up evaluation. An easy material gain of three pawns or more is excluded.
- **Brilliant** requires a sound piece offer, including an exchange sacrifice. The best reply must take the offered piece and gain at least 1.5 pawns after accounting for the initial capture and subsequent exchanges on that square. The move must lose under 2 points, keep at least 50 and have no competing choice already scoring 85 or more. In endings with at most six non-pawn pieces apart from kings, the move must be first with a lead of at least 10. This conservative rule can miss declined sacrifices.

### Practical play

**Tricky** is an extra annotation, so a single move can be both an inaccuracy and a practical trap. A Tricky count overlaps the ordinary grades. The detector considers checks, captures, promotions, material offers and new attacks on pieces. It skips book moves, routine recaptures, castling, forced responses, decisive positions, Chess960 and moves costing 10 points or more.

After the move, Maia predicts the defender's replies using the history up to that position. Tal checks the three most likely replies against Stockfish. A missing line gets a targeted search. Only legal, verified continuations at depth 14 or more count. If replies costing the defender at least 10 points account for at least half the predicted probability, the move earns **!?**. The displayed risk is a lower bound on Maia’s estimated error probability. Unchecked replies contribute nothing. The separate Pressure tool can examine the full reply list.

A fresh search can change a borderline evaluation. The quality grade remains available when Maia is unavailable. The native checks in `tool/tal_grading_test.dart` exercise the 16 historical decisions at 2000. Run this and `tool/review_validation_test.dart` with the same environment variables as the native tests above.

Analysis targets depth 16 with a 2.5-second position budget; achieved depth is shown. Live evaluations use shorter searches. The hypothetical threat overlay analyzes what the opponent could do after a pass; it is unavailable in check. Analysis branches are session-local. Endgame drills are playable positions, not tablebase-graded lessons. The browser supports the interface and puzzles, but native bot play and analysis require the desktop/mobile app. iOS has not been built or validated.

All progress stays on this device. The immutable puzzle pack uses compact JSON; every game, the puzzle history, the mistakes queue and the settings are separate files, so saving a move does not rewrite the rest. The first start of 0.4.0 moves the data of 0.3.1 into these files. Settings can save a backup, add one from another device without removing anything, and export all games as PGN. This project is AGPL-3.0-or-later; see `THIRD_PARTY.md` for component notices and source requirements.
