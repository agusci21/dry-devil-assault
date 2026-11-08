import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/modules/hashcat/domain/hashcat_restore_parser.dart';

void main() {
  test('false para contenido nulo o vacío', () {
    expect(HashcatRestoreParser.isResumable(null), isFalse);
    expect(HashcatRestoreParser.isResumable(''), isFalse);
    expect(HashcatRestoreParser.isResumable('   \n '), isFalse);
  });

  test('true para un restore con cabecera y sesión', () {
    expect(
      HashcatRestoreParser.isResumable(
        r'#$# hashcat restore file'
        '\n'
        r'--session job-1'
        '\n',
      ),
      isTrue,
    );
  });

  test('tolera la palabra session en mayúsculas', () {
    expect(
      HashcatRestoreParser.isResumable(
        r'#$#'
        ' SESSION=job-1',
      ),
      isTrue,
    );
  });

  test('false para basura o cabecera sin sesión', () {
    expect(HashcatRestoreParser.isResumable('basura'), isFalse);
    expect(HashcatRestoreParser.isResumable(r'#$# sin sesión'), isFalse);
    expect(HashcatRestoreParser.isResumable('--session job-1'), isFalse);
  });
}
