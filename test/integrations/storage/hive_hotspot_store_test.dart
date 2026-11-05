import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';

import 'package:dry_devil/integrations/storage/hive_hotspot_store.dart';

void main() {
  late Directory directory;
  late String boxName;
  var boxIndex = 0;

  setUpAll(() async {
    directory = await Directory.systemTemp.createTemp('dry_devil_hive_hotspot');
    Hive.init(directory.path);
  });

  setUp(() {
    boxName = 'hotspot_store_test_${boxIndex++}';
  });

  tearDown(() async {
    if (Hive.isBoxOpen(boxName)) await Hive.box<dynamic>(boxName).close();
    await Hive.deleteBoxFromDisk(boxName);
  });

  tearDownAll(() async {
    await Hive.close();
    if (await directory.exists()) await directory.delete(recursive: true);
  });

  test('documents its defaults', () {
    expect(HiveHotspotStore.defaultBoxName, 'dry_devil_hotspot');
    expect(HiveHotspotStore.defaultKey, 'config');
  });

  test('reads null from an empty box', () async {
    final store = HiveHotspotStore(boxName: boxName);

    expect(await store.read(), isNull);
  });

  test('writes and reads a hotspot roundtrip', () async {
    final store = HiveHotspotStore(boxName: boxName);
    const values = <String, Object?>{
      'ssid': 'DryDevil-ABC123',
      'password': 'Str0ng!Pass',
      'hidden': true,
      'enabled': false,
      'channel': 6,
    };

    await store.write(values);

    expect(await store.read(), values);
    expect(
      await Hive.box<dynamic>(boxName).get(HiveHotspotStore.defaultKey),
      values,
    );
  });

  test('reads null when the stored value is not a map', () async {
    final store = HiveHotspotStore(boxName: boxName);
    final box = await Hive.openBox<dynamic>(boxName);
    await box.put(HiveHotspotStore.defaultKey, 'not-a-map');

    expect(await store.read(), isNull);
  });

  test('normalizes non-string map keys', () async {
    final store = HiveHotspotStore(boxName: boxName);
    final box = await Hive.openBox<dynamic>(boxName);
    await box.put(HiveHotspotStore.defaultKey, {1: 'one', 'valid': true});

    expect(await store.read(), {'1': 'one', 'valid': true});
  });
}
