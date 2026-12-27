import 'storage_stub.dart' if (dart.library.io) 'storage_io.dart' as platform;

/// Named text records. Each one is saved on its own, so a move in the current
/// game never rewrites the games already finished.
abstract class Storage {
  Future<Map<String, String>> readAll();
  Future<void> write(String name, String value);
  Future<void> delete(String name);

  /// Sets an unreadable record aside instead of losing it.
  Future<void> quarantine(String name, String value);
}

Future<Storage> openStorage() => platform.openStorage();

class MemoryStorage implements Storage {
  final Map<String, String> records, quarantined = {};

  /// Names in the order they were written, for tests.
  final List<String> writes = [];
  MemoryStorage([Map<String, String>? records]) : records = records ?? {};
  @override
  Future<Map<String, String>> readAll() async => Map.of(records);
  @override
  Future<void> write(String name, String value) async {
    writes.add(name);
    records[name] = value;
  }

  @override
  Future<void> delete(String name) async => records.remove(name);
  @override
  Future<void> quarantine(String name, String value) async {
    quarantined[name] = value;
    records.remove(name);
  }
}
