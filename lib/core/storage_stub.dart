import 'package:shared_preferences/shared_preferences.dart';
import 'storage.dart';

Future<Storage> openStorage() async =>
    _PreferenceStorage(await SharedPreferences.getInstance());

/// Browser previews have no file system.
class _PreferenceStorage implements Storage {
  static const prefix = 'tal.v3/';
  final SharedPreferences prefs;
  _PreferenceStorage(this.prefs);
  @override
  Future<Map<String, String>> readAll() async => {
    for (final key in prefs.getKeys())
      if (key.startsWith(prefix) && !key.startsWith('${prefix}recovery/'))
        key.substring(prefix.length): prefs.getString(key) ?? '',
  };
  @override
  Future<void> write(String name, String value) async {
    if (!await prefs.setString('$prefix$name', value)) {
      throw StateError('write failed');
    }
  }

  @override
  Future<void> delete(String name) => prefs.remove('$prefix$name');
  @override
  Future<void> quarantine(String name, String value) async {
    await write('recovery/$name', value);
    await delete(name);
  }
}
