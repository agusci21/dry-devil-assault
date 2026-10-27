import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/logging/app_log_level.dart';
import 'package:dry_devil/core/logging/app_logger.dart';

import 'logging_test_helpers.dart';

void main() {
  test('filters entries below the minimum level', () async {
    final sink = RecordingSink();
    final logger = AppLogger(sink: sink, minLevel: AppLogLevel.warning);

    logger.debug('debug', 'no');
    logger.info('info', 'no');
    logger.warning('warn', 'sí');
    logger.error('error', 'sí');
    logger.fatal('fatal', 'sí');
    await logger.flush();

    expect(sink.entries.map((entry) => entry.event), ['warn', 'error', 'fatal']);
    expect(sink.flushCalls, 1);
  });

  test('adds context, UTC timestamp and data to every entry', () async {
    final sink = RecordingSink();
    final logger = AppLogger(
      sink: sink,
      minLevel: AppLogLevel.debug,
      clock: () => DateTime.utc(2026, 10, 22, 12, 0, 0),
      context: const <String, Object?>{'pid': 7, 'session': 's1'},
    );

    logger.info('app.start', 'inicio', data: const <String, Object?>{'v': 1});
    await logger.flush();

    final entry = sink.entries.single;
    expect(entry.timestamp, DateTime.utc(2026, 10, 22, 12));
    expect(entry.context, <String, Object?>{'pid': 7, 'session': 's1'});
    expect(entry.data, <String, Object?>{'v': 1});
  });

  test('uses the real clock and default empty context when not injected',
      () async {
    final sink = RecordingSink();
    final logger = AppLogger(sink: sink, minLevel: AppLogLevel.debug);
    final before = DateTime.now().toUtc();

    logger.info('app.start', 'inicio');
    await logger.flush();

    final timestamp = sink.entries.single.timestamp;
    expect(timestamp.isBefore(before), isFalse);
    expect(sink.entries.single.context, isEmpty);
  });

  test('never propagates sink write failures', () async {
    final sink = RecordingSink()..writeError = StateError('disk on fire');
    final logger = AppLogger(sink: sink, minLevel: AppLogLevel.debug);

    logger.error('app.error', 'boom');
    await Future<void>.delayed(Duration.zero);

    expect(sink.entries, isEmpty);
  });

  test('delegates flush and close to the sink', () async {
    final sink = RecordingSink();
    final logger = AppLogger(sink: sink);

    await logger.flush();
    await logger.close();

    expect(sink.flushCalls, 1);
    expect(sink.closeCalls, 1);
  });
}
