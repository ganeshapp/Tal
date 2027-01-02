import 'dart:convert';
import 'package:flutter/services.dart';

enum Sound {
  move('move'),
  capture('capture'),
  lowTime('low_time'),
  right('right'),
  wrong('wrong'),
  win('win'),
  lose('lose'),
  draw('draw');

  final String file;
  const Sound(this.file);
}

/// The few things Tal asks of the phone or Mac itself.
class Device {
  static const _channel = MethodChannel('tal/device');
  static bool soundsOn = true, hapticsOn = true;

  /// What was played, for tests. Not kept in a release build.
  static List<Sound>? log;

  static Future<void> loadSounds() => _quietly(
    () => _channel.invokeMethod<void>('loadSounds', [
      for (final s in Sound.values) 'assets/sounds/${s.file}.wav',
    ]),
  );

  static void play(Sound sound) {
    log?.add(sound);
    if (!soundsOn) return;
    _quietly(
      () => _channel.invokeMethod<void>(
        'play',
        'assets/sounds/${sound.file}.wav',
      ),
    );
  }

  static void tick() {
    if (hapticsOn) HapticFeedback.selectionClick();
  }

  static void thud() {
    if (hapticsOn) HapticFeedback.heavyImpact();
  }

  /// Asks where to save [text]. False means the person cancelled.
  static Future<bool> saveText(String name, String mime, String text) =>
      saveBytes(name, mime, utf8.encode(text));

  static Future<bool> saveBytes(
    String name,
    String mime,
    Uint8List bytes,
  ) async =>
      await _channel.invokeMethod<bool>('saveFile', {
        'name': name,
        'mime': mime,
        'bytes': bytes,
      }) ??
      false;

  /// Asks for a file and returns its text, or null when cancelled.
  static Future<String?> openText() =>
      _channel.invokeMethod<String>('openText');

  // Sounds are optional: a browser preview or a test has no host for them.
  static Future<void> _quietly(Future<void> Function() action) async {
    try {
      await action();
    } on MissingPluginException {
      return;
    } on PlatformException {
      return;
    }
  }
}
