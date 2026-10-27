import 'dart:io';

import 'package:dry_devil/core/logging/app_log_entry.dart';
import 'package:dry_devil/core/logging/i_log_sink.dart';

/// Mirrors log entries to stderr, which systemd captures in the journal.
///
/// This gives the operator a second audit path (`journalctl -u dry_devil`)
/// even if the log directory is temporarily unavailable or read-only.
final class StderrLogSink implements ILogSink {
  StderrLogSink({void Function(String line)? write})
    : _write = write ?? stderr.writeln;

  final void Function(String line) _write;

  @override
  Future<void> write(AppLogEntry entry) async {
    _write(_format(entry));
  }

  @override
  Future<void> flush() async {}

  @override
  Future<void> close() async {}

  String _format(AppLogEntry entry) {
    final suffix = entry.data.isEmpty ? '' : ' ${entry.toJson()['data']}';
    return '${entry.timestamp.toUtc().toIso8601String()} '
        '${entry.level.name.toUpperCase()} '
        '${entry.event}: ${entry.message}$suffix';
  }
}
