import 'dart:convert';

import 'package:dry_devil/core/logging/app_log_level.dart';

/// One immutable, structured log record.
///
/// Entries are serialized as one JSON object per line so they can be audited
/// over SSH with standard tools (`tail`, `grep`, `jq`) without a log server.
final class AppLogEntry {
  const AppLogEntry({
    required this.timestamp,
    required this.level,
    required this.event,
    required this.message,
    this.context = const {},
    this.data = const {},
  });

  /// Instant of the event. Always stored in UTC by [AppLogger].
  final DateTime timestamp;
  final AppLogLevel level;

  /// Stable machine-readable event name, e.g. `process.finish`.
  final String event;

  /// Human-readable explanation (Spanish, operator-facing).
  final String message;

  /// Fields repeated on every entry (pid, session, …).
  final Map<String, Object?> context;

  /// Event-specific fields (executable, exit code, error code, …).
  final Map<String, Object?> data;

  Map<String, Object?> toJson() {
    return <String, Object?>{
      'ts': timestamp.toUtc().toIso8601String(),
      'level': level.name,
      'event': event,
      'message': message,
      ...context,
      if (data.isNotEmpty) 'data': data,
    };
  }

  /// A single JSON line, without the trailing newline.
  String toJsonLine() => jsonEncode(toJson());
}
