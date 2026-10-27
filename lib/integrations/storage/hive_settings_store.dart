import 'package:hive/hive.dart';

import 'package:dry_devil/integrations/storage/i_settings_store.dart';

/// Hive-backed store for application settings.
///
/// The box is opened lazily inside this integration, never in the UI or cubit.
final class HiveSettingsStore implements ISettingsStore {
  const HiveSettingsStore({
    this.boxName = defaultBoxName,
    this.key = defaultKey,
  });

  static const String defaultBoxName = 'dry_devil_settings';
  static const String defaultKey = 'app_settings';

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
