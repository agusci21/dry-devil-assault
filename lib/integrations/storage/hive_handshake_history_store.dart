import 'package:hive/hive.dart';

import 'package:dry_devil/integrations/storage/i_handshake_history_store.dart';

/// Hive-backed store for handshake capture metadata.
///
/// The box is opened lazily inside this integration, never in the UI. The
/// `.22000` hash files live on disk; this box only keeps small documents.
final class HiveHandshakeHistoryStore implements IHandshakeHistoryStore {
  const HiveHandshakeHistoryStore({this.boxName = defaultBoxName});

  static const String defaultBoxName = 'handshake_captures';

  final String boxName;

  @override
  Future<void> write(String key, Map<String, dynamic> value) async {
    final box = await _box();
    await box.put(key, value);
  }

  @override
  Future<List<Map<String, dynamic>>> readAll() async {
    final box = await _box();
    final documents = <Map<String, dynamic>>[];
    for (final value in box.values) {
      final normalized = _normalize(value);
      if (normalized is Map<String, dynamic>) {
        documents.add(normalized);
      }
    }
    return documents;
  }

  Future<Box<dynamic>> _box() async {
    if (Hive.isBoxOpen(boxName)) return Hive.box<dynamic>(boxName);
    return Hive.openBox<dynamic>(boxName);
  }

  Object? _normalize(Object? value) {
    if (value is Map) {
      final map = <String, dynamic>{};
      for (final entry in value.entries) {
        map['${entry.key}'] = _normalize(entry.value);
      }
      return map;
    }
    if (value is List) {
      return [for (final item in value) _normalize(item)];
    }
    return value;
  }
}
