import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/logging/app_log_entry.dart';
import 'package:dry_devil/core/logging/app_log_level.dart';
import 'package:dry_devil/integrations/logging/tee_log_sink.dart';

import '../../core/logging/logging_test_helpers.dart';

void main() {
  test('forwards write, flush and close to every sink in order', () async {
    final first = RecordingSink();
    final second = RecordingSink();
    final sink = TeeLogSink([first, second]);
    final entry = AppLogEntry(
      timestamp: DateTime.utc(2026),
      level: AppLogLevel.info,
      event: 'app.ready',
      message: 'listo',
    );

    await sink.write(entry);
    await sink.flush();
    await sink.close();

    expect(first.entries, [entry]);
    expect(second.entries, [entry]);
    expect(first.flushCalls, 1);
    expect(second.flushCalls, 1);
    expect(first.closeCalls, 1);
    expect(second.closeCalls, 1);
  });
}
