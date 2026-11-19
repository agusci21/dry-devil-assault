import 'package:hive/hive.dart';

import 'package:dry_devil/integrations/storage/i_sharing_imports_store.dart';

/// [ISharingImportsStore] respaldado por una caja Hive abierta de forma lazy.
///
/// Es la única fuente de idempotencia: reimportar el mismo `bundleId` consulta
/// esta caja antes de duplicar capturas o jobs.
final class HiveSharingImportsStore implements ISharingImportsStore {
  const HiveSharingImportsStore({this.boxName = defaultBoxName});

  static const String defaultBoxName = 'sharing_imports';

  final String boxName;

  @override
  Future<void> write(String key, Map<String, dynamic> value) async {
    final box = await _box();
    await box.put(key, value);
  }

  @override
  Future<Map<String, dynamic>?> read(String key) async {
    final box = await _box();
    final normalized = _normalize(box.get(key));
    return normalized is Map<String, dynamic> ? normalized : null;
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
