import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/logging/app_log_level.dart';
import 'package:dry_devil/core/logging/i_app_logger.dart';
import 'package:dry_devil/core/logging/noop_app_logger.dart';
import 'package:dry_devil/integrations/app_lifecycle/app_lifecycle.dart';

final class _RecordingLogger extends IAppLogger {
  int flushCalls = 0;
  final List<String> events = <String>[];

  @override
  AppLogLevel get minLevel => AppLogLevel.debug;

  @override
  void log(
    AppLogLevel level,
    String event,
    String message, {
    Map<String, Object?> data = const {},
  }) {
    events.add(event);
  }

  @override
  Future<void> flush() async => flushCalls++;

  @override
  Future<void> close() async {}
}

void main() {
  group('AppLifecycle', () {
    test('close logs, flushes and invokes the injected exit with code 0',
        () async {
      int? captured;
      final logger = _RecordingLogger();
      final lifecycle = AppLifecycle(
        exitProcess: (code) => captured = code,
        logger: logger,
      );

      await lifecycle.close();

      expect(captured, 0);
      expect(logger.events, ['app.stop']);
      expect(logger.flushCalls, 1);
    });

    test('close works without an injected logger', () async {
      int? captured;
      final lifecycle = AppLifecycle(exitProcess: (code) => captured = code);

      await lifecycle.close();

      expect(captured, 0);
    });

    test('NoopAppLogger discards every level', () async {
      const logger = NoopAppLogger();
      logger
        ..debug('debug', 'd')
        ..info('info', 'i')
        ..warning('warning', 'w')
        ..error('error', 'e')
        ..fatal('fatal', 'f');
      await logger.flush();
      await logger.close();
      expect(logger.minLevel, AppLogLevel.fatal);
    });
  });
}
