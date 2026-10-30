import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';

import 'package:dry_devil/integrations/storage/hive_hashcat_job_store.dart';

void main() {
  late Directory directory;
  const boxName = 'hashcat_jobs_store_test';

  setUpAll(() async {
    directory = await Directory.systemTemp.createTemp('dry_devil_hive_hc');
    Hive.init(directory.path);
  });

  tearDownAll(() async {
    if (Hive.isBoxOpen(boxName)) await Hive.box<dynamic>(boxName).close();
    await Hive.deleteBoxFromDisk(boxName);
    await Hive.close();
    if (await directory.exists()) await directory.delete(recursive: true);
  });

  test('uses the default box name', () {
    expect(HiveHashcatJobStore.defaultBoxName, 'hashcat_jobs');
    expect(
      const HiveHashcatJobStore().boxName,
      HiveHashcatJobStore.defaultBoxName,
    );
  });

  test('writes, reads normalized maps and deletes keys', () async {
    const store = HiveHashcatJobStore(boxName: boxName);
    await store.write('first', {
      'name': 'job',
      'nested': {'count': 2, 1: 'one'},
      'items': [
        {'value': 3, 2: 'two'},
        'plain',
      ],
    });
    await store.write('second', {'name': 'other'});
    await Hive.box<dynamic>(boxName).put('not-a-map', 'ignored');

    var documents = await store.readAll();
    expect(documents, hasLength(2));
    expect(documents.first['nested'], {'count': 2, '1': 'one'});
    expect(documents.first['items'], [
      {'value': 3, '2': 'two'},
      'plain',
    ]);
    expect(documents.last['name'], 'other');

    await store.delete('first');
    documents = await store.readAll();
    expect(documents, hasLength(1));
    expect(documents.single['name'], 'other');
  });

  test('reads an empty box and reopens it after closing', () async {
    const store = HiveHashcatJobStore(boxName: boxName);
    await Hive.box<dynamic>(boxName).clear();
    expect(await store.readAll(), isEmpty);

    await store.write('third', {'name': 'again'});
    await Hive.box<dynamic>(boxName).close();

    expect(await store.readAll(), hasLength(1));
  });
}
