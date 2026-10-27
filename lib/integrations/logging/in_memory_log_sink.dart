import 'dart:async';
import 'dart:collection';

import 'package:dry_devil/core/logging/app_log_entry.dart';
import 'package:dry_devil/core/logging/i_log_feed.dart';
import 'package:dry_devil/core/logging/i_log_sink.dart';

/// [ILogSink] that keeps the most recent entries in memory and exposes them as
/// an [ILogFeed] for the in-app debug console.
///
/// The target is a Pi Zero 2 W with 512 MB of RAM, so the buffer is a bounded
/// ring: once [defaultMaxBacklog] entries are stored the oldest one is dropped.
/// The persistent record is still the rotated JSONL file; this buffer is
/// ephemeral and lost on restart.
final class InMemoryLogSink implements ILogSink, ILogFeed {
  InMemoryLogSink({int maxBacklog = defaultMaxBacklog})
    : _maxBacklog = maxBacklog {
    if (maxBacklog <= 0) {
      throw ArgumentError.value(
        maxBacklog,
        'maxBacklog',
        'must be greater than zero',
      );
    }
  }

  /// Default ring size: enough to debug a session without growing without bound.
  static const int defaultMaxBacklog = 500;

  final int _maxBacklog;
  final ListQueue<AppLogEntry> _entries = ListQueue<AppLogEntry>();

  /// Single broadcast controller: one per sink, so no listener is accumulated
  /// and `close()` releases it exactly once.
  final StreamController<AppLogEntry> _controller =
      StreamController<AppLogEntry>.broadcast();

  bool _closed = false;

  @override
  List<AppLogEntry> get backlog => List<AppLogEntry>.unmodifiable(_entries);

  @override
  Stream<AppLogEntry> get stream => _controller.stream;

  @override
  Future<void> write(AppLogEntry entry) async {
    if (_closed) return;
    _entries.addLast(entry);
    while (_entries.length > _maxBacklog) {
      _entries.removeFirst();
    }
    if (!_controller.isClosed) {
      _controller.add(entry);
    }
  }

  @override
  Future<void> flush() async {}

  @override
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    await _controller.close();
  }
}
