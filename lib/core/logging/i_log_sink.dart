import 'package:dry_devil/core/logging/app_log_entry.dart';

/// Destination of [AppLogEntry] records (file, stderr, in-memory test sink…).
///
/// Implementations must be safe to call from the UI isolate and must not throw
/// for recoverable I/O problems: logging must never break the audited app.
abstract interface class ILogSink {
  Future<void> write(AppLogEntry entry);

  /// Forces buffered records to be persisted.
  Future<void> flush();

  /// Releases owned resources (file handles, streams…).
  Future<void> close();
}
