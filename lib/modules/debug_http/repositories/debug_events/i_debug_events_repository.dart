import 'package:dry_devil/core/logging/app_log_entry.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/debug_http/repositories/debug_events/query/read_debug_events_query.dart';

/// Domain contract for reading the debug log backlog and its live feed.
abstract interface class IDebugEventsRepository {
  /// Reads the in-memory backlog (oldest first) applying [query].
  ///
  /// Synchronous on purpose: the backlog is already in memory (no file, no
  /// network), so there is no failure path to report and the result is always
  /// a [Success]. The `Result` wrapper keeps the repository contract uniform.
  Result<List<AppLogEntry>> read(ReadDebugEventsQuery query);

  /// Live entries, new ones only.
  ///
  /// Documented exception to the query/result pattern: a long-lived stream is
  /// not a single `Result`. The feed is a **broadcast** stream, so several
  /// subscribers (HTTP clients) can listen at once, and it is already filtered
  /// by level by the logger; this layer does not re-filter or buffer.
  Stream<AppLogEntry> watch();
}
