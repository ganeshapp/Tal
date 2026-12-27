import 'dart:convert';
import 'package:flutter/services.dart';
import 'chess.dart';

/// A moment from one of Mikhail Tal's games, and the whole game around it.
class TalPosition {
  final String id, white, black, event, result, note;
  final int year, ply;
  final List<String> moves;
  const TalPosition({
    required this.id,
    required this.white,
    required this.black,
    required this.event,
    required this.result,
    required this.note,
    required this.year,
    required this.ply,
    required this.moves,
  });
  factory TalPosition.fromJson(Map<String, dynamic> j) => TalPosition(
    id: j['id'],
    white: j['white'],
    black: j['black'],
    event: j['event'],
    result: j['result'],
    note: j['note'],
    year: j['year'],
    ply: j['ply'],
    moves: List<String>.from(j['moves']),
  );

  bool get talWhite => ply.isEven;
  String get opponent => (talWhite ? black : white).split(' ').last;
  String get players =>
      '${white.split(' ').last} – ${black.split(' ').last}, $year';
  String get move => moves[ply];

  /// A move at this moment in game notation, such as "19.Qxf7" or "21…Nf4".
  String numbered(String san, [int? at]) {
    final p = at ?? ply;
    return '${p ~/ 2 + 1}${p.isEven ? '.' : '…'}$san';
  }

  /// The game up to [plies] half-moves.
  GameRecord record({int? plies, int rating = 1500}) => GameRecord(
    id: id,
    startFen: initialFen,
    date: '$year',
    title: players,
    rating: rating,
    humanWhite: talWhite,
    moves: moves.take(plies ?? moves.length).toList(),
  );

  static List<TalPosition>? _all;
  static Future<List<TalPosition>> load() async =>
      _all ??= [
        for (final j
            in jsonDecode(
                  await rootBundle.loadString('assets/data/tal_positions.json'),
                )
                as List)
          TalPosition.fromJson(j),
      ];
}
