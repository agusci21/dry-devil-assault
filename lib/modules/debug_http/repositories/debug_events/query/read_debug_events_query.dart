import 'package:equatable/equatable.dart';

/// Filter for a read over the in-memory debug backlog.
///
/// The backlog is ephemeral (ring buffer) and already lives in memory, so this
/// query carries only presentation filters; it never triggers I/O.
///
/// Documented policy (no exceptions are thrown for bad values):
/// - [since] is **inclusive**: entries with `timestamp >= since` are returned.
/// - `limit == null` means "no limit".
/// - `limit <= 0` yields an empty list. Zero is a legitimate "nothing" request;
///   negative values are treated as invalid instead of throwing, so a malformed
///   HTTP query parameter can never break the debug endpoint.
/// - When both are set, [since] is applied first and then the **last** [limit]
///   entries of the filtered set are kept (newest last, matching the feed).
final class ReadDebugEventsQuery extends Equatable {
  const ReadDebugEventsQuery({this.limit, this.since});

  /// Maximum number of entries to return, oldest of the kept window first.
  final int? limit;

  /// Lower bound, inclusive, for the entry timestamp (`ts >= since`).
  final DateTime? since;

  @override
  List<Object?> get props => <Object?>[limit, since];
}
