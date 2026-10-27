import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/integrations/logging/global_error_reporter.dart';

import '../../core/logging/logging_test_helpers.dart';

void main() {
  test('handles Flutter errors, presents them and logs the stack', () {
    final logger = RecordingLogger();
    final presented = <FlutterErrorDetails>[];
    final reporter = GlobalErrorReporter(
      logger: logger,
      presentError: presented.add,
    );
    final details = FlutterErrorDetails(
      exception: StateError('build boom'),
      stack: StackTrace.current,
      library: 'widgets',
    );

    reporter.handleFlutterError(details);

    final entry = logger.events('flutter.error').single;
    expect(entry.level.name, 'fatal');
    expect(entry.message, contains('build boom'));
    expect(entry.data['library'], 'widgets');
    expect(entry.data['stack'], contains('global_error_reporter_test.dart'));
    expect(presented, [details]);
  });

  test('handles Flutter errors without optional library or stack', () {
    final logger = RecordingLogger();
    final reporter = GlobalErrorReporter(
      logger: logger,
      presentError: (_) {},
    );

    reporter.handleFlutterError(
      FlutterErrorDetails(
        exception: StateError('sin stack'),
        library: null,
        stack: null,
      ),
    );

    final entry = logger.events('flutter.error').single;
    expect(entry.data.containsKey('library'), isFalse);
    expect(entry.data.containsKey('stack'), isFalse);
  });

  test('handles uncaught platform errors and returns true', () {
    final logger = RecordingLogger();
    final reporter = GlobalErrorReporter(
      logger: logger,
      presentError: (_) {},
    );

    final handled = reporter.handlePlatformError(
      StateError('async boom'),
      StackTrace.current,
    );

    expect(handled, isTrue);
    final entry = logger.events('platform.error').single;
    expect(entry.level.name, 'fatal');
    expect(entry.message, contains('async boom'));
    expect(entry.data['stack'], isNotEmpty);
  });

  test('install wires both global handlers', () {
    final logger = RecordingLogger();
    final reporter = GlobalErrorReporter(
      logger: logger,
      presentError: (_) {},
    );
    final previousFlutter = FlutterError.onError;
    final previousPlatform = PlatformDispatcher.instance.onError;
    FlutterError.onError = (_) {};
    PlatformDispatcher.instance.onError = null;
    addTearDown(() {
      FlutterError.onError = previousFlutter;
      PlatformDispatcher.instance.onError = previousPlatform;
    });

    reporter.install(force: true);

    expect(FlutterError.onError, reporter.handleFlutterError);
    expect(PlatformDispatcher.instance.onError, isNotNull);

    FlutterError.onError!(
      FlutterErrorDetails(exception: StateError('installed'), library: null),
    );
    expect(logger.events('flutter.error'), hasLength(1));
    final handled = PlatformDispatcher.instance.onError!(
      StateError('installed async'),
      StackTrace.current,
    );
    expect(handled, isTrue);
    expect(logger.events('platform.error'), hasLength(1));
  });

  test('install preserves a test/binding error handler unless forced', () {
    final logger = RecordingLogger();
    final reporter = GlobalErrorReporter(
      logger: logger,
      presentError: (_) {},
    );
    final previousFlutter = FlutterError.onError;
    final previousPlatform = PlatformDispatcher.instance.onError;
    FlutterError.onError = (_) {};
    addTearDown(() {
      FlutterError.onError = previousFlutter;
      PlatformDispatcher.instance.onError = previousPlatform;
    });

    reporter.install();

    expect(FlutterError.onError, isNot(reporter.handleFlutterError));
  });

  test('chains a previous platform handler after logging', () {
    final logger = RecordingLogger();
    final reporter = GlobalErrorReporter(
      logger: logger,
      presentError: (_) {},
    );
    final previousFlutter = FlutterError.onError;
    final previousPlatform = PlatformDispatcher.instance.onError;
    var previousCalls = 0;
    PlatformDispatcher.instance.onError = (error, stack) {
      previousCalls++;
      return false;
    };
    addTearDown(() {
      FlutterError.onError = previousFlutter;
      PlatformDispatcher.instance.onError = previousPlatform;
    });

    reporter.install();

    final handled = PlatformDispatcher.instance.onError!(
      StateError('chained'),
      StackTrace.current,
    );

    expect(handled, isFalse);
    expect(previousCalls, 1);
    expect(logger.events('platform.error'), hasLength(1));
  });
}
