import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';

import 'package:dry_devil/integrations/storage/hive_settings_store.dart';

void main() {
  late Directory directory;
  late String boxName;
  var boxIndex = 0;

  setUpAll(() async {
    directory = await Directory.systemTemp.createTemp(
      'dry_devil_hive_settings',
    );
    Hive.init(directory.path);
  });

  setUp(() {
    boxName = 'settings_store_test_${boxIndex++}';
  });

  tearDown(() async {
    if (Hive.isBoxOpen(boxName)) await Hive.box<dynamic>(boxName).close();
    await Hive.deleteBoxFromDisk(boxName);
  });

  tearDownAll(() async {
    await Hive.close();
    if (await directory.exists()) await directory.delete(recursive: true);
  });

  test('reads null from an empty box', () async {
    final store = HiveSettingsStore(boxName: boxName);

    expect(await store.read(), isNull);
  });

  test('writes and reads a settings roundtrip', () async {
    final store = HiveSettingsStore(boxName: boxName);
    const values = <String, Object?>{
      'logDirectory': '/var/log/dry_devil',
      'logLevel': 'debug',
      'debugHttpEnabled': true,
      'debugHttpPort': 8080,
    };

    await store.write(values);

    expect(await store.read(), values);
    expect(
      await Hive.box<dynamic>(boxName).get(HiveSettingsStore.defaultKey),
      values,
    );
  });

  test('reads null when the stored value is not a map', () async {
    final store = HiveSettingsStore(boxName: boxName);
    final box = await Hive.openBox<dynamic>(boxName);
    await box.put(HiveSettingsStore.defaultKey, 'not-a-map');

    expect(await store.read(), isNull);
  });

  test('normalizes non-string map keys', () async {
    final store = HiveSettingsStore(boxName: boxName);
    final box = await Hive.openBox<dynamic>(boxName);
    await box.put(HiveSettingsStore.defaultKey, {1: 'one', 'valid': true});

    expect(await store.read(), {'1': 'one', 'valid': true});
  });
}
