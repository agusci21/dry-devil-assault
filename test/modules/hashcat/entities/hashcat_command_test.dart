import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/modules/hashcat/entities/hashcat_command.dart';

void main() {
  test('preview une ejecutable y argumentos sin comillas innecesarias', () {
    const command = HashcatCommand(
      executable: 'hashcat',
      arguments: ['-m', '22000', '-a', '0'],
      workingDirectory: '/tmp/job',
    );
    expect(command.preview, 'hashcat -m 22000 -a 0');
    expect(command.workingDirectory, '/tmp/job');
  });

  test('preview cita rutas con espacios y comillas', () {
    const spaced = HashcatCommand(
      executable: 'hashcat',
      arguments: ['/tmp/mi captura.hc22000', '/tmp/words.txt'],
    );
    expect(
      spaced.preview,
      "hashcat '/tmp/mi captura.hc22000' /tmp/words.txt",
    );

    const quoted = HashcatCommand(
      executable: 'hashcat',
      arguments: ["it's", 'dice "hola"', ''],
    );
    expect(
      quoted.preview,
      r"""hashcat 'it'\''s' 'dice "hola"' ''""",
    );
  });

  test('toMap/fromMap hace round-trip', () {
    const command = HashcatCommand(
      executable: 'hashcat',
      arguments: ['--restore'],
      workingDirectory: '/tmp/job',
    );
    expect(HashcatCommand.fromMap(command.toMap()), command);
  });

  test('fromMap tolera campos ausentes y tipos distintos', () {
    final copy = HashcatCommand.fromMap({
      'executable': ' hashcat ',
      'arguments': ['-m', 22000, null],
      'workingDirectory': ' /tmp ',
    });
    expect(copy!.executable, 'hashcat');
    expect(copy.arguments, ['-m', '22000', '']);
    expect(copy.workingDirectory, '/tmp');

    final noWorkdir = HashcatCommand.fromMap({
      'executable': 'hashcat',
      'workingDirectory': ' ',
    });
    expect(noWorkdir!.workingDirectory, isNull);
    expect(noWorkdir.arguments, isEmpty);

    final noArgs = HashcatCommand.fromMap({
      'executable': 'hashcat',
      'arguments': 'x',
    });
    expect(noArgs!.arguments, isEmpty);
  });

  test('fromMap devuelve null sin ejecutable', () {
    expect(HashcatCommand.fromMap(null), isNull);
    expect(HashcatCommand.fromMap('x'), isNull);
    expect(HashcatCommand.fromMap({}), isNull);
    expect(HashcatCommand.fromMap({'executable': ' '}), isNull);
  });

  test('es value-equal', () {
    const a = HashcatCommand(executable: 'hashcat', arguments: ['-m']);
    const b = HashcatCommand(executable: 'hashcat', arguments: ['-m']);
    expect(a, b);
    expect(a.hashCode, b.hashCode);
    expect(a, isNot(const HashcatCommand(executable: 'hashcat', arguments: [])));
  });
}
