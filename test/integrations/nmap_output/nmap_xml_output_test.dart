import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/integrations/nmap_output/nmap_xml_output.dart';

Future<void> _chmod(String path, String mode) async {
  final result = await Process.run('chmod', [mode, path]);
  expect(result.exitCode, 0, reason: 'chmod $mode $path');
}

void main() {
  test('writes, reads and removes the scratch report', () async {
    final output = await const NmapXmlOutputFactory().create();
    final file = File(output.path);
    await file.writeAsString('<nmaprun/>');

    expect(await output.readAndDelete(), '<nmaprun/>');
    expect(await file.exists(), isFalse);
    expect(await file.parent.exists(), isFalse);
  });

  test('returns null when the report was not written', () async {
    final output = await const NmapXmlOutputFactory().create();
    final file = File(output.path);

    expect(await output.readAndDelete(), isNull);
    expect(await file.parent.exists(), isFalse);
  });

  test('discards reports larger than the memory bound', () async {
    final output = await const NmapXmlOutputFactory(maxBytes: 8).create();
    final file = File(output.path);
    await file.writeAsString('123456789');

    expect(await output.readAndDelete(), isNull);
    expect(await file.parent.exists(), isFalse);
  });

  test('returns null when the report cannot be read', () async {
    final output = await const NmapXmlOutputFactory().create();
    final file = File(output.path);
    await file.writeAsString('<nmaprun/>');
    await _chmod(file.path, '000');

    expect(await output.readAndDelete(), isNull);
    expect(await file.parent.exists(), isFalse);
  });

  test('ignores failures while removing the scratch directory', () async {
    final output = await const NmapXmlOutputFactory().create();
    final file = File(output.path);
    final directory = file.parent;
    await file.writeAsString('<nmaprun/>');
    await _chmod(directory.path, '500');

    expect(await output.readAndDelete(), '<nmaprun/>');
    expect(await directory.exists(), isTrue);

    await _chmod(directory.path, '700');
    await directory.delete(recursive: true);
  });
}
