import 'dart:async';

import 'package:dry_devil/core/logging/app_log_entry.dart';
import 'package:dry_devil/core/logging/app_log_level.dart';
import 'package:dry_devil/core/logging/i_app_logger.dart';
import 'package:dry_devil/core/logging/i_log_sink.dart';

/// Default [IAppLogger] implementation.
///
/// It filters by [minLevel], adds shared [context] (pid, session…) and forwards
/// entries to an [ILogSink]. Writes are fire-and-forget so a slow SD card never
/// blocks the touch UI; [flush] is used at shutdown and by tests.
final class AppLogger extends IAppLogger {
  AppLogger({
    required ILogSink sink,
    this.minLevel = AppLogLevel.info,
    DateTime Function()? clock,
    Map<String, Object?> context = const {},
  }) : _sink = sink,
       _clock = clock ?? DateTime.now,
       _context = Map<String, Object?>.unmodifiable(context);

  final ILogSink _sink;
  final DateTime Function() _clock;
  final Map<String, Object?> _context;

  @override
  final AppLogLevel minLevel;

  @override
  void log(
    AppLogLevel level,
    String event,
    String message, {
    Map<String, Object?> data = const {},
  }) {
    if (!minLevel.allows(level)) return;
    final entry = AppLogEntry(
      timestamp: _clock().toUtc(),
      level: level,
      event: event,
      message: message,
      context: _context,
      data: data,
    );
    unawaited(_writeSafely(entry));
  }

  Future<void> _writeSafely(AppLogEntry entry) async {
    try {
      await _sink.write(entry);
    } catch (_) {
      // A broken log sink must never crash the app being audited.
    }
  }

  @override
  Future<void> flush() => _sink.flush();

  @override
  Future<void> close() => _sink.close();
}
