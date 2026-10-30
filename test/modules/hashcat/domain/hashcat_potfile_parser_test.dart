import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/modules/hashcat/domain/hashcat_potfile_parser.dart';

void main() {
  test('parsea hash:password y conserva los dos puntos internos', () {
    final findings = HashcatPotfileParser.parse(
      'hash1:pass1\nhash2:pa:ss:word\n',
    );
    expect(findings, hasLength(2));
    expect(findings.first.hash, 'hash1');
    expect(findings.first.password, 'pass1');
    expect(findings.last.hash, 'hash2');
    expect(findings.last.password, 'pa:ss:word');
  });

  test('ignora líneas vacías y comentarios', () {
    final findings = HashcatPotfileParser.parse(
      '\n# comentario\n\nhash:pass\n',
    );
    expect(findings, hasLength(1));
    expect(findings.single.hash, 'hash');
  });

  test('tolera CRLF y CR final', () {
    expect(
      HashcatPotfileParser.parse('a:b\r\nc:d\r\n')
          .map((finding) => '${finding.hash}:${finding.password}'),
      ['a:b', 'c:d'],
    );
    expect(
      HashcatPotfileParser.parse('a:b\r').single.password,
      'b',
    );
  });

  test('deduplica por hash y gana la última aparición', () {
    final findings = HashcatPotfileParser.parse(
      'hash:vieja\nhash:nueva\notro:pass\n',
    );
    expect(findings, hasLength(2));
    expect(findings.first.hash, 'hash');
    expect(findings.first.password, 'nueva');
    expect(findings.last.hash, 'otro');
  });

  test('acepta un hash sin contraseña', () {
    final finding = HashcatPotfileParser.parse('solo-hash').single;
    expect(finding.hash, 'solo-hash');
    expect(finding.password, '');
  });

  test('descarta líneas sin hash y recorta espacios del hash', () {
    expect(HashcatPotfileParser.parse(':solo-pass'), isEmpty);
    expect(HashcatPotfileParser.parse('  hash  :pass').single.hash, 'hash');
  });

  test('contenido vacío devuelve una lista vacía', () {
    expect(HashcatPotfileParser.parse(''), isEmpty);
  });
}
