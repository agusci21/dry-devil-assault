import 'package:hive/hive.dart';

import 'package:dry_devil/integrations/storage/i_hashcat_job_store.dart';

/// [IHashcatJobStore] respaldado por una caja Hive abierta de forma lazy.
///
/// La caja guarda solo documentos pequeños; los hashes, potfiles y logs de
/// cada trabajo viven en el filesystem.
final class HiveHashcatJobStore implements IHashcatJobStore {
  const HiveHashcatJobStore({this.boxName = defaultBoxName});

  static const String defaultBoxName = 'hashcat_jobs';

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

  @override
  Future<void> delete(String key) async {
    final box = await _box();
    await box.delete(key);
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
