import 'package:hive/hive.dart';

import 'package:dry_devil/integrations/storage/i_bettercap_store.dart';

/// [IBettercapStore] respaldado por Hive.
///
/// Las cajas se abren de forma perezosa en la integración, nunca en la UI. No
/// usa adapters: los documentos se guardan como mapas JSON-like normalizados.
final class HiveBettercapStore implements IBettercapStore {
  const HiveBettercapStore({
    this.runsBoxName = defaultRunsBoxName,
    this.settingsBoxName = defaultSettingsBoxName,
    this.settingsKey = defaultSettingsKey,
  });

  static const String defaultRunsBoxName = 'bettercap_runs';
  static const String defaultSettingsBoxName = 'bettercap_settings';
  static const String defaultSettingsKey = 'config';

  final String runsBoxName;
  final String settingsBoxName;
  final String settingsKey;

  @override
  Future<void> writeRun(Map<String, dynamic> run) async {
    final id = '${run['id'] ?? ''}'.trim();
    final key = id.isEmpty
        ? 'run_${DateTime.now().microsecondsSinceEpoch}'
        : _runKey(id);
    final box = await _box(runsBoxName);
    await box.put(key, _normalize(run));
  }

  @override
  Future<List<Map<String, dynamic>>> readRuns() async {
    final box = await _box(runsBoxName);
    final documents = <Map<String, dynamic>>[];
    for (final value in box.values) {
      final normalized = _normalize(value);
      if (normalized is Map<String, dynamic>) documents.add(normalized);
    }
    return documents;
  }

  @override
  Future<void> deleteRun(String id) async {
    final box = await _box(runsBoxName);
    await box.delete(_runKey(id));
  }

  @override
  Future<void> writeSettings(Map<String, dynamic> settings) async {
    final box = await _box(settingsBoxName);
    await box.put(settingsKey, _normalize(settings));
  }

  @override
  Future<Map<String, dynamic>?> readSettings() async {
    final box = await _box(settingsBoxName);
    final normalized = _normalize(box.get(settingsKey));
    return normalized is Map<String, dynamic> ? normalized : null;
  }

  String _runKey(String id) => id.startsWith('run_') ? id : 'run_$id';

  Future<Box<dynamic>> _box(String name) async {
    if (Hive.isBoxOpen(name)) return Hive.box<dynamic>(name);
    return Hive.openBox<dynamic>(name);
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
