import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';

import 'package:dry_devil/integrations/storage/hive_handshake_history_store.dart';

void main() {
  late Directory directory;
  const boxName = 'handshake_history_store_test';

  setUpAll(() async {
    directory = await Directory.systemTemp.createTemp('dry_devil_hive_hs');
    Hive.init(directory.path);
  });

  tearDownAll(() async {
    if (Hive.isBoxOpen(boxName)) await Hive.box<dynamic>(boxName).close();
    await Hive.deleteBoxFromDisk(boxName);
    await Hive.close();
    if (await directory.exists()) await directory.delete(recursive: true);
  });

  test('writes and reads normalized JSON-like maps', () async {
    const store = HiveHandshakeHistoryStore(boxName: boxName);
    await store.write('first', {
      'name': 'capture',
      'nested': {'count': 2, 1: 'one'},
      'items': [
        {'value': 3, 2: 'two'},
        'plain',
      ],
    });
    await store.write('second', {'name': 'other'});
    await Hive.box<dynamic>(boxName).put('not-a-map', 'ignored');

    final documents = await store.readAll();
    expect(documents, hasLength(2));
    expect(documents.first['nested'], {'count': 2, '1': 'one'});
    expect(documents.first['items'], [
      {'value': 3, '2': 'two'},
      'plain',
    ]);
    expect(documents.last['name'], 'other');
  });

  test('reopens the box and reads an empty one', () async {
    const store = HiveHandshakeHistoryStore(boxName: boxName);
    await Hive.box<dynamic>(boxName).clear();
    expect(await store.readAll(), isEmpty);
    await store.write('third', {'name': 'again'});
    expect(await store.readAll(), hasLength(1));
  });
}
