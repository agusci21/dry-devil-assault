import 'package:hive/hive.dart';

import 'package:dry_devil/integrations/storage/i_hotspot_store.dart';

/// Hive-backed store for the own WiFi hotspot configuration.
///
/// The box is opened lazily inside this integration, never in the UI or cubit.
final class HiveHotspotStore implements IHotspotStore {
  const HiveHotspotStore({
    this.boxName = defaultBoxName,
    this.key = defaultKey,
  });

  static const String defaultBoxName = 'dry_devil_hotspot';
  static const String defaultKey = 'config';

  final String boxName;
  final String key;

  @override
  Future<Map<String, Object?>?> read() async {
    final box = await _box();
    final value = box.get(key);
    if (value is! Map) return null;
    return <String, Object?>{
      for (final entry in value.entries) '${entry.key}': entry.value,
    };
  }

  @override
  Future<void> write(Map<String, Object?> values) async {
    final box = await _box();
    await box.put(key, values);
  }

  Future<Box<dynamic>> _box() async {
    if (Hive.isBoxOpen(boxName)) return Hive.box<dynamic>(boxName);
    return Hive.openBox<dynamic>(boxName);
  }
}
