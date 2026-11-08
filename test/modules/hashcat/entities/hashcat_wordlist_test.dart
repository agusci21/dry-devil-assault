import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/modules/hashcat/entities/hashcat_wordlist.dart';

void main() {
  group('HashcatWordlistSource', () {
    test('etiquetas y resolución tolerante', () {
      expect(HashcatWordlistSource.system.label, 'Sistema');
      expect(HashcatWordlistSource.bundled.label, 'Incluido');
      expect(HashcatWordlistSource.custom.label, 'Personalizado');
      expect(HashcatWordlistSource.ssid.label, 'SSID del objetivo');
      expect(
        HashcatWordlistSource.fromName(' SSID '),
        HashcatWordlistSource.ssid,
      );
      expect(
        HashcatWordlistSource.fromName('custom'),
        HashcatWordlistSource.custom,
      );
      expect(
        HashcatWordlistSource.fromName('bundled'),
        HashcatWordlistSource.bundled,
      );
      expect(
        HashcatWordlistSource.fromName('desconocido'),
        HashcatWordlistSource.system,
      );
      expect(
        HashcatWordlistSource.fromName(null),
        HashcatWordlistSource.system,
      );
    });
  });

  group('HashcatWordlist', () {
    test('approxLines estima líneas a partir del tamaño', () {
      const wordlist = HashcatWordlist(
        name: 'rockyou',
        path: '/usr/share/wordlists/rockyou.txt',
        source: HashcatWordlistSource.system,
        sizeBytes: 139921497,
      );
      expect(
        wordlist.approxLines,
        139921497 ~/ HashcatWordlist.averageLineBytes,
      );
    });

    test('approxLines es null sin tamaño o con tamaño no positivo', () {
      const noSize = HashcatWordlist(
        name: 'x',
        path: '/x',
        source: HashcatWordlistSource.custom,
      );
      const zero = HashcatWordlist(
        name: 'x',
        path: '/x',
        source: HashcatWordlistSource.custom,
        sizeBytes: 0,
      );
      const negative = HashcatWordlist(
        name: 'x',
        path: '/x',
        source: HashcatWordlistSource.custom,
        sizeBytes: -5,
      );
      expect(noSize.approxLines, isNull);
      expect(zero.approxLines, isNull);
      expect(negative.approxLines, isNull);
    });

    test('toMap/fromMap hace round-trip', () {
      const wordlist = HashcatWordlist(
        name: 'candidates',
        path: '/jobs/1/candidates.txt',
        source: HashcatWordlistSource.ssid,
        sizeBytes: 1200,
      );
      final copy = HashcatWordlist.fromMap(wordlist.toMap());
      expect(copy, wordlist);
      expect(copy!.approxLines, 120);
    });

    test('toMap/fromMap conserva el origen incluido', () {
      const wordlist = HashcatWordlist(
        name: 'dd_common.txt',
        path: '/resources/wordlists/dd_common.txt',
        source: HashcatWordlistSource.bundled,
        sizeBytes: 900,
      );
      final copy = HashcatWordlist.fromMap(wordlist.toMap());
      expect(copy, wordlist);
      expect(copy!.source, HashcatWordlistSource.bundled);
    });

    test('fromMap tolera tipos y campos ausentes', () {
      final copy = HashcatWordlist.fromMap({
        'name': ' rockyou ',
        'path': ' /words.txt ',
        'source': 'CUSTOM',
        'sizeBytes': '1000',
      });
      expect(copy, isNotNull);
      expect(copy!.name, 'rockyou');
      expect(copy.path, '/words.txt');
      expect(copy.source, HashcatWordlistSource.custom);
      expect(copy.sizeBytes, 1000);

      final minimal = HashcatWordlist.fromMap({'name': 'x', 'path': '/x'});
      expect(minimal!.source, HashcatWordlistSource.system);
      expect(minimal.sizeBytes, isNull);
      expect(minimal.approxLines, isNull);

      final numeric = HashcatWordlist.fromMap({
        'name': 'x',
        'path': '/x',
        'sizeBytes': 1000.5,
      });
      expect(numeric!.sizeBytes, 1000);
    });

    test('fromMap devuelve null para mapas inválidos', () {
      expect(HashcatWordlist.fromMap(null), isNull);
      expect(HashcatWordlist.fromMap(1), isNull);
      expect(HashcatWordlist.fromMap({'name': 'x'}), isNull);
      expect(HashcatWordlist.fromMap({'path': '/x'}), isNull);
      expect(HashcatWordlist.fromMap({'name': '', 'path': '/x'}), isNull);
    });

    test('es value-equal', () {
      const a = HashcatWordlist(
        name: 'a',
        path: '/a',
        source: HashcatWordlistSource.system,
      );
      const b = HashcatWordlist(
        name: 'a',
        path: '/a',
        source: HashcatWordlistSource.system,
      );
      expect(a, b);
      expect(a.hashCode, b.hashCode);
      expect(
        a,
        isNot(
          const HashcatWordlist(
            name: 'a',
            path: '/b',
            source: HashcatWordlistSource.system,
          ),
        ),
      );
    });
  });
}
