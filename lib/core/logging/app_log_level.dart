/// Severity of an application log entry.
///
/// The order matters: a logger configured with [info] writes [info] and every
/// level below it, but drops [debug] entries. That keeps the default kiosk log
/// small on the Raspberry Pi while allowing verbose diagnostics when the
/// operator raises the level in Ajustes.
enum AppLogLevel {
  debug,
  info,
  warning,
  error,
  fatal;

  /// Parses a persisted level name (the value chosen in Ajustes and stored in
  /// Hive). Accepts `debug`, `info`, `warn`/`warning`, `error` and `fatal`.
  ///
  /// Unknown values fall back to [fallback] instead of failing the boot: a
  /// corrupted setting must never prevent the operator from using the app (or
  /// from reading the logs that explain the problem).
  static AppLogLevel fromName(
    String? value, {
    AppLogLevel fallback = AppLogLevel.info,
  }) {
    if (value == null) return fallback;
    final normalized = value.trim().toLowerCase();
    if (normalized == 'warn') return AppLogLevel.warning;
    for (final level in AppLogLevel.values) {
      if (level.name == normalized) return level;
    }
    return fallback;
  }

  /// Whether an entry at [level] is emitted when this level is the minimum.
  bool allows(AppLogLevel level) => level.index >= index;
}
