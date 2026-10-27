import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:dry_devil/core/logging/i_app_logger.dart';

/// Installs global Flutter/platform handlers that persist otherwise invisible
/// crashes.
///
/// Cubit failures and command failures are logged at their boundaries; this
/// reporter covers the remaining surface: build/layout exceptions and
/// unhandled asynchronous errors.
final class GlobalErrorReporter {
  GlobalErrorReporter({
    required IAppLogger logger,
    void Function(FlutterErrorDetails details)? presentError,
  }) : _logger = logger,
       _presentError = presentError ?? FlutterError.presentError;

  final IAppLogger _logger;
  final void Function(FlutterErrorDetails details) _presentError;

  void install({bool force = false}) {
    final current = FlutterError.onError;
    if (force || current == null || current == FlutterError.presentError) {
      FlutterError.onError = handleFlutterError;
    }
    final previousPlatform = PlatformDispatcher.instance.onError;
    PlatformDispatcher.instance.onError = (error, stack) {
      final handled = handlePlatformError(error, stack);
      if (previousPlatform == null) return handled;
      return previousPlatform(error, stack);
    };
  }

  void handleFlutterError(FlutterErrorDetails details) {
    _logger.fatal(
      'flutter.error',
      details.exceptionAsString(),
      data: <String, Object?>{
        'library': ?details.library,
        'stack': ?details.stack?.toString(),
      },
    );
    unawaited(_logger.flush());
    _presentError(details);
  }

  bool handlePlatformError(Object error, StackTrace stack) {
    _logger.fatal(
      'platform.error',
      '$error',
      data: <String, Object?>{'stack': '$stack'},
    );
    unawaited(_logger.flush());
    return true;
  }
}
