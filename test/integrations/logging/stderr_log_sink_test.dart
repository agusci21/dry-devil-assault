import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/logging/app_log_entry.dart';
import 'package:dry_devil/core/logging/app_log_level.dart';
import 'package:dry_devil/integrations/logging/stderr_log_sink.dart';

void main() {
  final timestamp = DateTime.utc(2026, 10, 22, 12, 0, 0);

  test('formats an entry with its event and data', () async {
    final lines = <String>[];
    final sink = StderrLogSink(write: lines.add);

    await sink.write(
      AppLogEntry(
        timestamp: timestamp,
        level: AppLogLevel.error,
        event: 'process.finish',
        message: 'nmap falló.',
        data: const <String, Object?>{'exitCode': 1},
      ),
    );
    await sink.flush();
    await sink.close();

    expect(lines.single, contains('2026-10-22T12:00:00.000Z'));
    expect(lines.single, contains('ERROR'));
    expect(lines.single, contains('process.finish: nmap falló.'));
    expect(lines.single, contains('exitCode: 1'));
  });

  test('omits the data suffix when there is no data', () async {
    final lines = <String>[];
    final sink = StderrLogSink(write: lines.add);

    await sink.write(
      AppLogEntry(
        timestamp: timestamp,
        level: AppLogLevel.info,
        event: 'app.ready',
        message: 'listo',
      ),
    );

    expect(lines.single.endsWith('app.ready: listo'), isTrue);
  });
}
