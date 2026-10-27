import 'package:dry_devil/core/logging/app_log_entry.dart';
import 'package:dry_devil/core/logging/i_log_feed.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/debug_http/repositories/debug_events/i_debug_events_repository.dart';
import 'package:dry_devil/modules/debug_http/repositories/debug_events/query/read_debug_events_query.dart';

/// `IDebugEventsRepository` implementation over the logger's [ILogFeed].
///
/// Does not read files or parse JSONL: the feed owns the ring buffer and the
/// entry format, this repository only filters and snapshots it.
final class DebugEventsRepository implements IDebugEventsRepository {
  const DebugEventsRepository({required ILogFeed feed}) : _feed = feed;

  final ILogFeed _feed;

  /// Filters the backlog snapshot by `since` (inclusive) and keeps the last
  /// `limit` entries. `limit <= 0` returns an empty list; see
  /// [ReadDebugEventsQuery] for the full policy.
  @override
  Result<List<AppLogEntry>> read(ReadDebugEventsQuery query) {
    final limit = query.limit;
    if (limit != null && limit <= 0) {
      return Success(List<AppLogEntry>.unmodifiable(const <AppLogEntry>[]));
    }

    final since = query.since;
    final filtered = <AppLogEntry>[
      for (final entry in _feed.backlog)
        if (since == null || !entry.timestamp.isBefore(since)) entry,
    ];

    final start = limit == null || filtered.length <= limit
        ? 0
        : filtered.length - limit;

    return Success(List<AppLogEntry>.unmodifiable(filtered.sublist(start)));
  }

  /// The feed is already a broadcast stream filtered by level.
  @override
  Stream<AppLogEntry> watch() => _feed.stream;
}
