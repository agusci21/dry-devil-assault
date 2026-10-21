import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/modules/nmap/entities/nmap_command.dart';
import 'package:dry_devil/modules/nmap/entities/nmap_scan_config.dart';

NmapCommand buildCommand({bool sudo = true}) {
  return NmapCommand(
    executable: sudo ? 'sudo' : 'nmap',
    arguments: sudo
        ? const ['-n', 'nmap', '-sS', '192.168.1.1']
        : const ['-sS', '192.168.1.1'],
    tokens: [
      if (sudo) const NmapCommandToken(text: 'sudo', kind: NmapTokenKind.sudo),
      if (sudo) const NmapCommandToken(text: '-n', kind: NmapTokenKind.option),
      const NmapCommandToken(text: 'nmap', kind: NmapTokenKind.executable),
      const NmapCommandToken(
        text: '-sS',
        kind: NmapTokenKind.option,
        step: NmapStep.scan,
      ),
      const NmapCommandToken(
        text: '--script=vuln',
        kind: NmapTokenKind.script,
        step: NmapStep.detection,
      ),
      const NmapCommandToken(
        text: '192.168.1.1',
        kind: NmapTokenKind.target,
        step: NmapStep.target,
      ),
    ],
    segments: const [
      NmapCommandSegment(title: 'sudo -n', description: 'Eleva privilegios.'),
      NmapCommandSegment(
        title: '-sS',
        description: 'TCP SYN.',
        step: NmapStep.scan,
      ),
      NmapCommandSegment(
        title: '192.168.1.1',
        description: 'Objetivo.',
        step: NmapStep.target,
      ),
    ],
    summary: 'Resumen.',
    isSudo: sudo,
    targets: const ['192.168.1.1'],
  );
}

void main() {
  group('NmapCommandToken', () {
    test('is value-equal and exposes its step', () {
      const a = NmapCommandToken(
        text: '-sS',
        kind: NmapTokenKind.option,
        step: NmapStep.scan,
      );
      const b = NmapCommandToken(
        text: '-sS',
        kind: NmapTokenKind.option,
        step: NmapStep.scan,
      );
      expect(a, b);
      expect(a.hashCode, b.hashCode);
      expect(a.step, NmapStep.scan);
    });
  });

  group('NmapCommandSegment', () {
    test('is value-equal and exposes its step', () {
      const a = NmapCommandSegment(
        title: '-sS',
        description: 'TCP SYN.',
        step: NmapStep.scan,
      );
      const b = NmapCommandSegment(
        title: '-sS',
        description: 'TCP SYN.',
        step: NmapStep.scan,
      );
      expect(a, b);
      expect(a.hashCode, b.hashCode);
      expect(a.step, NmapStep.scan);
    });
  });

  group('NmapCommand', () {
    test('display joins the preview tokens', () {
      final command = buildCommand();
      expect(command.display, 'sudo -n nmap -sS --script=vuln 192.168.1.1');
      expect(command.isSudo, isTrue);
      expect(command.targets, ['192.168.1.1']);
    });

    test('is value-equal', () {
      expect(buildCommand(), buildCommand());
      expect(buildCommand().hashCode, buildCommand().hashCode);
      expect(buildCommand(sudo: false), isNot(buildCommand()));
    });

    test('non-sudo command display', () {
      expect(
        buildCommand(sudo: false).display,
        'nmap -sS --script=vuln 192.168.1.1',
      );
    });
  });
}
