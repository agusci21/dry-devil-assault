import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';

import 'package:dry_devil/integrations/storage/hive_bettercap_store.dart';
import 'package:dry_devil/integrations/storage/hive_bootstrap.dart';

void main() {
  late Directory directory;
  late HiveBettercapStore store;
  late String runsBoxName;
  late String settingsBoxName;
  var counter = 0;

  setUpAll(() async {
    directory = await Directory.systemTemp.createTemp('dd_bettercap_hive');
    await HiveBootstrap.initForApp(directoryResolver: () async => directory);
  });

  setUp(() {
    counter += 1;
    runsBoxName = 'bettercap_runs_test_$counter';
    settingsBoxName = 'bettercap_settings_test_$counter';
    store = HiveBettercapStore(
      runsBoxName: runsBoxName,
      settingsBoxName: settingsBoxName,
    );
  });

  tearDown(() async {
    for (final name in [runsBoxName, settingsBoxName]) {
      if (Hive.isBoxOpen(name)) await Hive.box<dynamic>(name).close();
      await Hive.deleteBoxFromDisk(name);
    }
  });

  tearDownAll(() async {
    await Hive.close();
    if (await directory.exists()) await directory.delete(recursive: true);
  });

  group('HiveBettercapStore runs', () {
    test('guarda y lee ejecuciones normalizadas bajo run_<id>', () async {
      await store.writeRun({
        'id': 'abc',
        'result': 'success',
        'nested': {'count': 2, 1: 'one'},
        'items': [
          {'value': 3, 2: 'two'},
          'plain',
        ],
      });
      await store.writeRun({'id': 'def', 'result': 'failed'});
      await Hive.box<dynamic>(runsBoxName).put('not-a-map', 'ignored');

      final runs = await store.readRuns();

      expect(runs, hasLength(2));
      expect(runs.first['id'], 'abc');
      expect(runs.first['nested'], {'count': 2, '1': 'one'});
      expect(runs.first['items'], [
        {'value': 3, '2': 'two'},
        'plain',
      ]);
      expect(runs.last['result'], 'failed');
      expect(
        Hive.box<dynamic>(runsBoxName).get('run_abc'),
        isA<Map<dynamic, dynamic>>(),
      );
    });

    test('usa una clave de reserva si la ejecución no trae id', () async {
      await store.writeRun({'result': 'failed'});

      final runs = await store.readRuns();

      expect(runs, hasLength(1));
      expect(runs.single['result'], 'failed');
      expect(Hive.box<dynamic>(runsBoxName).length, 1);
    });

    test('lee una caja vacía', () async {
      expect(await store.readRuns(), isEmpty);
    });

    test('borra por id y por clave completa', () async {
      await store.writeRun({'id': 'abc'});
      await store.writeRun({'id': 'def'});

      await store.deleteRun('abc');
      await store.deleteRun('run_def');

      expect(await store.readRuns(), isEmpty);
    });
  });

  group('HiveBettercapStore settings', () {
    test('guarda y lee la configuración normalizada', () async {
      await store.writeSettings({
        'schema_version': 1,
        'plan': {
          'steps': [
            {'index': 0, 1: 'uno'},
          ],
        },
      });

      final settings = await store.readSettings();

      expect(settings, {
        'schema_version': 1,
        'plan': {
          'steps': [
            {'index': 0, '1': 'uno'},
          ],
        },
      });
    });

    test('devuelve null si falta la configuración o está corrupta', () async {
      expect(await store.readSettings(), isNull);

      await Hive.box<dynamic>(settingsBoxName).put('config', 'no-es-un-mapa');

      expect(await store.readSettings(), isNull);
    });
  });
}
