/// Query to read the most recent DoS runs.
final class FindDosHistoryQuery {
  const FindDosHistoryQuery({int limit = 50}) : limit = limit < 1 ? 1 : limit;

  /// Maximum number of entries to return; always at least 1.
  final int limit;
}
