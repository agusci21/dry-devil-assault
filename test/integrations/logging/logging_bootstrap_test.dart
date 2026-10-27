import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/constants/app_constants.dart';
import 'package:dry_devil/core/logging/app_log_level.dart';
import 'package:dry_devil/integrations/logging/in_memory_log_sink.dart';
import 'package:dry_devil/integrations/logging/logging_bootstrap.dart';

import '../../core/logging/logging_test_helpers.dart';

void main() {
  late Directory directory;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('dd_log_boot_');
  });

  tearDown(() async {
    if (await directory.exists()) await directory.delete(recursive: true);
  });

  test('uses the custom directory first and mirrors to stderr', () async {
    final stderr = RecordingSink();
    final attempted = <String>[];
    final file = RecordingSink();
    final logger = await LoggingBootstrap.init(
      directory: '${directory.path}/custom',
      minLevel: AppLogLevel.debug,
      appSupportDirectory: () async => Directory('${directory.path}/support'),
      fileSinkFactory: (path) async {
        attempted.add(path);
        return file;
      },
      stderrSink: stderr,
      clock: () => DateTime.utc(2026, 10, 22, 12),
      processId: 99,
    );
    await logger.flush();

    expect(attempted, ['${directory.path}/custom']);
    expect(logger.minLevel, AppLogLevel.debug);
    final ready = stderr.events('logging.ready').single;
    expect(ready.data['path'], '${directory.path}/custom/dry_devil.log');
    expect(ready.data['level'], 'debug');
    expect(ready.data['custom'], isTrue);
    expect(stderr.entries.last.context['pid'], 99);
    await logger.close();
  });

  test(
    'falls back to the default directory when the custom one fails',
    () async {
      final attempted = <String>[];
      final logger = await LoggingBootstrap.init(
        directory: '${directory.path}/custom',
        fileSinkFactory: (path) async {
          attempted.add(path);
          if (path == '${directory.path}/custom') {
            throw const FileSystemException('read-only');
          }
          return RecordingSink();
        },
        stderrSink: RecordingSink(),
      );

      expect(attempted.take(2), [
        '${directory.path}/custom',
        AppConstants.defaultLogDirectory,
      ]);
      await logger.close();
    },
  );

  test('falls back from default to app-support and then to temp', () async {
    final attempted = <String>[];
    final logger = await LoggingBootstrap.init(
      appSupportDirectory: () async => Directory('${directory.path}/support'),
      fileSinkFactory: (path) async {
        attempted.add(path);
        if (path == '${Directory.systemTemp.path}/dry_devil/logs') {
          return RecordingSink();
        }
        throw const FileSystemException('no');
      },
      stderrSink: RecordingSink(),
    );

    expect(attempted, [
      AppConstants.defaultLogDirectory,
      '${directory.path}/support/dry_devil/logs',
      '${Directory.systemTemp.path}/dry_devil/logs',
    ]);
    await logger.close();
  });

  test('uses the temporary directory when app-support lookup throws', () async {
    final attempted = <String>[];
    final logger = await LoggingBootstrap.init(
      appSupportDirectory: () async => throw StateError('no plugin'),
      fileSinkFactory: (path) async {
        attempted.add(path);
        if (path == AppConstants.defaultLogDirectory) {
          throw const FileSystemException('no');
        }
        return RecordingSink();
      },
      stderrSink: RecordingSink(),
    );

    expect(attempted, [
      AppConstants.defaultLogDirectory,
      '${Directory.systemTemp.path}/dry_devil/logs',
    ]);
    await logger.close();
  });

  test('logs a warning when no persistent sink can be opened', () async {
    final stderr = RecordingSink();
    final memory = InMemoryLogSink();
    final logger = await LoggingBootstrap.init(
      directory: '${directory.path}/custom',
      appSupportDirectory: () async => Directory('${directory.path}/support'),
      fileSinkFactory: (_) async =>
          throw const FileSystemException('not writable'),
      stderrSink: stderr,
      memorySink: memory,
      clock: () => DateTime.utc(2026),
    );
    await logger.flush();

    final warning = stderr.events('logging.file_unavailable').single;
    expect(warning.level, AppLogLevel.warning);
    expect(warning.data['error'], contains('not writable'));
    expect(warning.data['requested'], '${directory.path}/custom');
    expect(warning.data['candidates'], [
      '${directory.path}/custom',
      AppConstants.defaultLogDirectory,
      '${directory.path}/support/dry_devil/logs',
      '${Directory.systemTemp.path}/dry_devil/logs',
    ]);
    expect(
      memory.backlog.map((entry) => entry.event),
      contains('logging.file_unavailable'),
    );
    // The logger keeps working even without a file sink.
    logger.info('after.failure', 'still alive');
    await logger.flush();
    expect(stderr.events('after.failure'), hasLength(1));
    await logger.close();
  });

  test(
    'uses the default directory first when no custom one is given',
    () async {
      final attempted = <String>[];
      final stderr = RecordingSink();
      final logger = await LoggingBootstrap.init(
        appSupportDirectory: () async => throw StateError('no plugin'),
        fileSinkFactory: (path) async {
          attempted.add(path);
          return RecordingSink();
        },
        stderrSink: stderr,
      );

      await logger.flush();
      expect(attempted, [AppConstants.defaultLogDirectory]);
      final ready = stderr.events('logging.ready').single;
      expect(ready.data['custom'], isFalse);
      await logger.close();
    },
  );

  test('ignores empty or whitespace-only custom directories', () async {
    for (final value in <String?>['', '   ']) {
      final attempted = <String>[];
      final logger = await LoggingBootstrap.init(
        directory: value,
        appSupportDirectory: () async => Directory('${directory.path}/support'),
        fileSinkFactory: (path) async {
          attempted.add(path);
          return RecordingSink();
        },
        stderrSink: RecordingSink(),
      );

      expect(attempted, [AppConstants.defaultLogDirectory]);
      await logger.close();
    }
  });

  test('skips duplicated candidates', () async {
    final attempted = <String>[];
    final logger = await LoggingBootstrap.init(
      directory: LoggingBootstrap.defaultDirectory,
      appSupportDirectory: () async => Directory('/var/log'),
      fileSinkFactory: (path) async {
        attempted.add(path);
        return RecordingSink();
      },
      stderrSink: RecordingSink(),
    );

    expect(attempted, [AppConstants.defaultLogDirectory]);
    await logger.close();
  });

  test('writes debug entries when the minimum level is debug', () async {
    final file = RecordingSink();
    final logger = await LoggingBootstrap.init(
      directory: '${directory.path}/custom',
      minLevel: AppLogLevel.debug,
      fileSinkFactory: (_) async => file,
      stderrSink: RecordingSink(),
    );
    logger.debug('verbose', 'detail');
    await logger.flush();

    expect(file.events('verbose').single.level, AppLogLevel.debug);
    await logger.close();
  });

  test('drops info entries when the minimum level is warning', () async {
    final file = RecordingSink();
    final logger = await LoggingBootstrap.init(
      directory: '${directory.path}/custom',
      minLevel: AppLogLevel.warning,
      fileSinkFactory: (_) async => file,
      stderrSink: RecordingSink(),
    );
    logger.info('info.event', 'discarded');
    logger.warning('warning.event', 'kept');
    await logger.flush();

    expect(file.events('info.event'), isEmpty);
    expect(file.events('logging.ready'), isEmpty);
    expect(file.events('warning.event'), hasLength(1));
    await logger.close();
  });

  test('mirrors the same entries to the in-memory sink', () async {
    final file = RecordingSink();
    final stderr = RecordingSink();
    final memory = InMemoryLogSink();
    final logger = await LoggingBootstrap.init(
      directory: '${directory.path}/custom',
      fileSinkFactory: (_) async => file,
      stderrSink: stderr,
      memorySink: memory,
      clock: () => DateTime.utc(2026, 10, 22, 12),
    );
    await logger.flush();

    final expected = file.entries
        .map((entry) => '${entry.level.name}:${entry.event}')
        .toList();
    expect(expected, contains('info:logging.ready'));
    expect(
      stderr.entries.map((entry) => '${entry.level.name}:${entry.event}'),
      expected,
    );
    expect(
      memory.backlog.map((entry) => '${entry.level.name}:${entry.event}'),
      expected,
    );
    await logger.close();
  });

  test('works without a memory sink (no regression)', () async {
    final stderr = RecordingSink();
    final logger = await LoggingBootstrap.init(
      directory: '${directory.path}/custom',
      fileSinkFactory: (_) async => RecordingSink(),
      stderrSink: stderr,
    );
    await logger.flush();

    expect(stderr.events('logging.ready'), hasLength(1));
    await logger.close();
  });

  test('default sink factory creates the real log file', () async {
    final logger = await LoggingBootstrap.init(
      directory: directory.path,
      stderrSink: RecordingSink(),
    );
    await logger.flush();
    await logger.close();

    expect(
      await File('${directory.path}/${LoggingBootstrap.logFileName}').exists(),
      isTrue,
    );
  });

  test('accepts an injected stderr sink and PID', () async {
    final stderr = RecordingSink();
    final logger = await LoggingBootstrap.init(
      directory: '${directory.path}/custom',
      minLevel: AppLogLevel.warning,
      fileSinkFactory: (_) async =>
          throw const FileSystemException('not writable'),
      stderrSink: stderr,
      processId: 1234,
    );
    await logger.flush();

    expect(logger.minLevel, AppLogLevel.warning);
    expect(stderr.entries.single.context['pid'], 1234);
  });
}
