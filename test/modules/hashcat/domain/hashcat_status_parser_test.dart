import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/modules/hashcat/domain/hashcat_status_parser.dart';

void main() {
  group('HashcatStatusSnapshot', () {
    test('fraction acota y evita división por cero', () {
      expect(const HashcatStatusSnapshot().fraction, 0);
      expect(
        const HashcatStatusSnapshot(progressDone: 1, progressTotal: 4).fraction,
        0.25,
      );
      expect(
        const HashcatStatusSnapshot(progressDone: 9, progressTotal: 4).fraction,
        1,
      );
      expect(
        const HashcatStatusSnapshot(progressDone: -1, progressTotal: 4).fraction,
        0,
      );
    });

    test('es value-equal', () {
      const a = HashcatStatusSnapshot(status: 'Running', progressDone: 1);
      const b = HashcatStatusSnapshot(status: 'Running', progressDone: 1);
      expect(a, b);
      expect(a.hashCode, b.hashCode);
      expect(
        a,
        isNot(const HashcatStatusSnapshot(status: 'Paused', progressDone: 1)),
      );
    });
  });

  group('parseLine texto', () {
    test('devuelve null para líneas vacías o irrelevantes', () {
      expect(HashcatStatusParser.parseLine('   '), isNull);
      expect(
        HashcatStatusParser.parseLine('Session.........: hashcat'),
        isNull,
      );
    });

    test('parsea Status', () {
      final snapshot = HashcatStatusParser.parseLine(
        'Status...........: Running',
      );
      expect(snapshot!.status, 'Running');
      expect(snapshot.progressTotal, 0);
    });

    test('parsea Progress', () {
      final snapshot = HashcatStatusParser.parseLine(
        'Progress.........: 123/456 (26.97%)',
      );
      expect(snapshot!.progressDone, 123);
      expect(snapshot.progressTotal, 456);
      expect(snapshot.fraction, closeTo(123 / 456, 1e-9));
    });

    test('parsea Recovered incluidos los ceros', () {
      final snapshot = HashcatStatusParser.parseLine(
        'Recovered........: 1/2 (50.00%) Digests',
      );
      expect(snapshot!.recoveredHashes, 1);
      expect(snapshot.totalHashes, 2);

      final zero = HashcatStatusParser.parseLine(
        'Recovered........: 0/0 (0.00%) Digests',
      );
      expect(zero!.recoveredHashes, 0);
      expect(zero.totalHashes, 0);
      expect(zero.fraction, 0);
    });

    test('convierte todas las unidades de velocidad a H/s', () {
      final cases = <String, double>{
        'Speed.#1.........: 1234 H/s': 1234,
        'Speed.Dev.#1.....: 12.5 kH/s': 12500,
        'Speed.Dev.#1.....: 1.2 MH/s': 1200000,
        'Speed.Dev.#1.....: 2.5 GH/s': 2500000000,
        'Speed.Dev.#1.....: 1.5 TH/s': 1500000000000,
      };
      for (final entry in cases.entries) {
        final snapshot = HashcatStatusParser.parseLine(entry.key);
        expect(snapshot, isNotNull, reason: entry.key);
        expect(
          snapshot!.speedHps,
          closeTo(entry.value, 0.001),
          reason: entry.key,
        );
      }
    });

    test('una línea de velocidad ilegible no aporta datos', () {
      expect(
        HashcatStatusParser.parseLine('Speed.#1.........: -- H/s'),
        isNull,
      );
      expect(
        HashcatStatusParser.parseLine('Speed.#1.........: . H/s'),
        isNull,
      );
    });

    test('parsea Time.Estimated con segundos restantes', () {
      final snapshot = HashcatStatusParser.parseLine(
        'Time.Estimated...: Wed Oct 28 12:00:00 2026 (3600 secs)',
      );
      expect(
        snapshot!.estimatedStop,
        'Wed Oct 28 12:00:00 2026 (3600 secs)',
      );
      expect(snapshot.etaSeconds, 3600);
    });

    test('Time.Estimated -- se reconoce pero no aporta texto', () {
      final snapshot = HashcatStatusParser.parseLine(
        'Time.Estimated...: --',
      );
      expect(snapshot, isNotNull);
      expect(snapshot!.estimatedStop, isNull);
      expect(snapshot.etaSeconds, isNull);
    });

    test('Progress inconsistente se conserva y la fracción se acota', () {
      final snapshot = HashcatStatusParser.parseLine(
        'Progress.........: 500/100',
      );
      expect(snapshot!.progressDone, 500);
      expect(snapshot.progressTotal, 100);
      expect(snapshot.fraction, 1);
    });
  });

  group('parseLine JSON', () {
    test('parsea un objeto completo', () {
      final snapshot = HashcatStatusParser.parseLine(
        '{"status":"Running","progress":[10,20],'
        '"recovered_hashes":[1,2],"speed":1234.5,'
        '"estimated_stop":1700000000,"eta":60}',
      );
      expect(snapshot!.status, 'Running');
      expect(snapshot.progressDone, 10);
      expect(snapshot.progressTotal, 20);
      expect(snapshot.recoveredHashes, 1);
      expect(snapshot.totalHashes, 2);
      expect(snapshot.speedHps, 1234.5);
      expect(snapshot.etaSeconds, 60);
      expect(snapshot.estimatedStop, '2023-11-14T22:13:20.000Z');
    });

    test('acepta status numérico y progress de un solo elemento', () {
      final numeric = HashcatStatusParser.parseLine(
        '{"status":2,"progress":[1,4]}',
      );
      expect(numeric!.status, '2');

      final single = HashcatStatusParser.parseLine('{"progress":[7]}');
      expect(single!.progressDone, 7);
      expect(single.progressTotal, 0);
    });

    test('tolera claves ausentes y progress de tipo raro', () {
      final partial = HashcatStatusParser.parseLine('{"progress":[5,10]}');
      expect(partial!.status, isNull);
      expect(partial.fraction, 0.5);

      final weird = HashcatStatusParser.parseLine(
        '{"progress":"half","status":"Running"}',
      );
      expect(weird!.progressDone, 0);
      expect(weird.status, 'Running');
    });

    test('usa recovered_salts o digests para el total', () {
      expect(
        HashcatStatusParser.parseLine(
          '{"recovered_hashes":[0,0],"recovered_salts":[0,4]}',
        )!.totalHashes,
        4,
      );
      expect(
        HashcatStatusParser.parseLine(
          '{"recovered_hashes":[0,0],"recovered_digests":[0,3]}',
        )!.totalHashes,
        3,
      );
      expect(
        HashcatStatusParser.parseLine(
          '{"recovered_hashes":[0,0],"digests":[0,2]}',
        )!.totalHashes,
        2,
      );
    });

    test('recovered_hashes admite número suelto y listas cortas', () {
      final single = HashcatStatusParser.parseLine(
        '{"recovered_hashes":3}',
      );
      expect(single!.recoveredHashes, 3);
      expect(single.totalHashes, 0);

      final shortList = HashcatStatusParser.parseLine(
        '{"recovered_hashes":[1],"recovered_salts":[2]}',
      );
      expect(shortList!.recoveredHashes, 1);
      expect(shortList.totalHashes, 0);
    });

    test('parsea velocidad desde speed_monitor anidado', () {
      expect(
        HashcatStatusParser.parseLine(
          '{"speed_monitor":[[1234.5],[2345.6]]}',
        )!.speedHps,
        1234.5,
      );
      expect(
        HashcatStatusParser.parseLine(
          '{"speed_monitor":[{"speed":99.5}]}',
        )!.speedHps,
        99.5,
      );
    });

    test('tolera tipos distintos en speed, eta y progress', () {
      expect(
        HashcatStatusParser.parseLine('{"speed":"1.5"}')!.speedHps,
        1.5,
      );
      expect(
        HashcatStatusParser.parseLine(
          '{"speed":true,"status":"Running"}',
        )!.speedHps,
        isNull,
      );
      expect(
        HashcatStatusParser.parseLine('{"eta":true,"status":"Running"}')!
            .etaSeconds,
        isNull,
      );
      expect(
        HashcatStatusParser.parseLine('{"eta":"30"}')!.etaSeconds,
        30,
      );
      expect(
        HashcatStatusParser.parseLine('{"time_estimated":45}')!.etaSeconds,
        45,
      );
      expect(
        HashcatStatusParser.parseLine(
          '{"progress":["5","10"],"speed":1000}',
        )!.progressDone,
        5,
      );
      expect(
        HashcatStatusParser.parseLine(
          '{"progress":[1.9,2.9]}',
        )!.progressTotal,
        2,
      );
    });

    test('acepta estimated_stop textual', () {
      expect(
        HashcatStatusParser.parseLine('{"estimated_stop":"soon"}')!
            .estimatedStop,
        'soon',
      );
    });

    test('devuelve null cuando no hay datos', () {
      expect(HashcatStatusParser.parseLine('{}'), isNull);
      expect(HashcatStatusParser.parseLine('{invalid'), isNull);
      expect(HashcatStatusParser.parseLine('{"estimated_stop":"--"}'), isNull);
      expect(HashcatStatusParser.parseLine('{"estimated_stop":0}'), isNull);
      expect(HashcatStatusParser.parseLine('{"speed_monitor":"abc"}'), isNull);
      expect(
        HashcatStatusParser.parseLine('{"recovered_hashes":[]}'),
        isNull,
      );
    });
  });
}
