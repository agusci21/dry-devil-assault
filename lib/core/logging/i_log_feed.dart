import 'package:dry_devil/core/logging/app_log_entry.dart';

/// Read-only view of the recent [AppLogEntry] records kept in memory.
///
/// This is the contract the debug console consumes: an immutable backlog for
/// the initial snapshot plus a live stream for new entries. Implementations own
/// the buffer; callers never mutate it.
abstract interface class ILogFeed {
  /// Recent entries, oldest first. The returned list is an immutable snapshot.
  List<AppLogEntry> get backlog;

  /// Live entries, new ones only. Broadcast, so it supports several listeners
  /// (HTTP clients, tests) at once.
  Stream<AppLogEntry> get stream;
}
