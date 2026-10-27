import 'dart:async';

import 'package:dry_devil/core/logging/app_log_entry.dart';
import 'package:dry_devil/core/logging/app_log_level.dart';
import 'package:dry_devil/core/logging/i_app_logger.dart';
import 'package:dry_devil/core/logging/i_log_sink.dart';

/// In-memory sink used by logging tests.
final class RecordingSink implements ILogSink {
  final List<AppLogEntry> entries = <AppLogEntry>[];
  int flushCalls = 0;
  int closeCalls = 0;
  Object? writeError;
  Object? flushError;
  Object? closeError;

  List<AppLogEntry> events(String name) =>
      entries.where((entry) => entry.event == name).toList();

  @override
  Future<void> write(AppLogEntry entry) async {
    if (writeError != null) throw writeError!;
    entries.add(entry);
  }

  @override
  Future<void> flush() async {
    flushCalls++;
    if (flushError != null) throw flushError!;
  }

  @override
  Future<void> close() async {
    closeCalls++;
    if (closeError != null) throw closeError!;
  }
}

/// In-memory logger used by repository/integration tests.
final class RecordingLogger extends IAppLogger {
  RecordingLogger({this.minLevel = AppLogLevel.debug});

  final List<AppLogEntry> entries = <AppLogEntry>[];
  int flushCalls = 0;
  int closeCalls = 0;

  @override
  final AppLogLevel minLevel;

  @override
  void log(
    AppLogLevel level,
    String event,
    String message, {
    Map<String, Object?> data = const {},
  }) {
    entries.add(
      AppLogEntry(
        timestamp: DateTime.utc(2026, 1, 1),
        level: level,
        event: event,
        message: message,
        data: data,
      ),
    );
  }

  List<AppLogEntry> events(String name) =>
      entries.where((entry) => entry.event == name).toList();

  @override
  Future<void> flush() async => flushCalls++;

  @override
  Future<void> close() async => closeCalls++;
}

/// Sink whose writes block until the test opens the gate.
final class GatedSink implements ILogSink {
  final Completer<void> gate = Completer<void>();
  final List<AppLogEntry> entries = <AppLogEntry>[];

  @override
  Future<void> write(AppLogEntry entry) async {
    await gate.future;
    entries.add(entry);
  }

  @override
  Future<void> flush() async {}

  @override
  Future<void> close() async {}
}
