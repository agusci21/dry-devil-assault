import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/modules/hashcat/entities/hashcat_job_status.dart';

void main() {
  test('cada estado tiene etiqueta no vacía y única', () {
    final labels = HashcatJobStatus.values.map((status) => status.label);
    expect(labels, everyElement(isNotEmpty));
    expect(labels.toSet(), hasLength(HashcatJobStatus.values.length));
  });

  test('isActive marca solo los estados con proceso vivo', () {
    const active = {
      HashcatJobStatus.running,
      HashcatJobStatus.paused,
      HashcatJobStatus.pausedThermal,
    };
    for (final status in HashcatJobStatus.values) {
      expect(status.isActive, active.contains(status), reason: status.name);
    }
  });

  test('isTerminal marca los estados sin reanudación', () {
    const terminal = {
      HashcatJobStatus.completed,
      HashcatJobStatus.exhausted,
      HashcatJobStatus.stopped,
      HashcatJobStatus.failed,
    };
    for (final status in HashcatJobStatus.values) {
      expect(status.isTerminal, terminal.contains(status), reason: status.name);
    }
  });

  test('fromName resuelve nombres y cae en queued', () {
    for (final status in HashcatJobStatus.values) {
      expect(HashcatJobStatus.fromName(status.name), status);
    }
    expect(
      HashcatJobStatus.fromName(' PAUSED_THERMAL '),
      HashcatJobStatus.pausedThermal,
    );
    expect(HashcatJobStatus.fromName('interrupted'), HashcatJobStatus.queued);
    expect(HashcatJobStatus.fromName(null), HashcatJobStatus.queued);
  });
}
