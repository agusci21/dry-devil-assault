// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:hive/hive.dart';

import 'package:dry_devil/integrations/storage/i_trusted_devices_store.dart';

/// [ITrustedDevicesStore] respaldado por una caja Hive abierta de forma lazy.
///
/// La caja guarda solo documentos pequeños (identidad, etiqueta, endpoints y
/// fechas); no contiene secretos privados.
final class HiveTrustedDevicesStore implements ITrustedDevicesStore {
  const HiveTrustedDevicesStore({this.boxName = defaultBoxName});

  static const String defaultBoxName = 'trusted_devices';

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
