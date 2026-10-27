import 'package:dry_devil/core/logging/app_log_level.dart';
import 'package:dry_devil/core/logging/i_app_logger.dart';

/// Logger used when none is injected (tests, isolated widgets).
///
/// Keeping the default as a no-op lets every integration depend on logging
/// without forcing existing call sites or tests to build a file logger.
final class NoopAppLogger extends IAppLogger {
  const NoopAppLogger();

  @override
  AppLogLevel get minLevel => AppLogLevel.fatal;

  @override
  void log(
    AppLogLevel level,
    String event,
    String message, {
    Map<String, Object?> data = const {},
  }) {}

  @override
  Future<void> flush() async {}

  @override
  Future<void> close() async {}
}
