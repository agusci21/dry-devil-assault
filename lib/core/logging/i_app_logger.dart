import 'package:dry_devil/core/logging/app_log_level.dart';

/// Cross-cutting logging contract used by integrations, repositories and the
/// composition root.
///
/// Logging is deliberately injected (constructor injection) instead of being a
/// global singleton: tests use [NoopAppLogger] or a recording fake, and the
/// production implementation is built once in `main()`.
abstract class IAppLogger {
  const IAppLogger();

  /// Entries below this level are discarded before serialization.
  AppLogLevel get minLevel;

  void log(
    AppLogLevel level,
    String event,
    String message, {
    Map<String, Object?> data = const {},
  });

  void debug(
    String event,
    String message, {
    Map<String, Object?> data = const {},
  }) => log(AppLogLevel.debug, event, message, data: data);

  void info(
    String event,
    String message, {
    Map<String, Object?> data = const {},
  }) => log(AppLogLevel.info, event, message, data: data);

  void warning(
    String event,
    String message, {
    Map<String, Object?> data = const {},
  }) => log(AppLogLevel.warning, event, message, data: data);

  void error(
    String event,
    String message, {
    Map<String, Object?> data = const {},
  }) => log(AppLogLevel.error, event, message, data: data);

  void fatal(
    String event,
    String message, {
    Map<String, Object?> data = const {},
  }) => log(AppLogLevel.fatal, event, message, data: data);

  /// Waits until every previously emitted entry has been persisted.
  Future<void> flush();

  /// Flushes and releases the underlying sink.
  Future<void> close();
}
