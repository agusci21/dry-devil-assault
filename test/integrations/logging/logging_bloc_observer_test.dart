import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/integrations/logging/logging_bloc_observer.dart';

import '../../core/logging/logging_test_helpers.dart';

void main() {
  test('logs Cubit lifecycle at debug level', () async {
    final logger = RecordingLogger();
    final observer = LoggingBlocObserver(logger: logger);
    final cubit = _TestCubit();

    observer.onCreate(cubit);
    observer.onClose(cubit);
    await cubit.close();

    expect(logger.events('bloc.create').single.level.name, 'debug');
    expect(logger.events('bloc.close').single.level.name, 'debug');
  });

  test('logs uncaught Cubit errors with bloc type and stack', () async {
    final logger = RecordingLogger();
    final observer = LoggingBlocObserver(logger: logger);
    final cubit = _TestCubit();

    observer.onError(cubit, StateError('cubit boom'), StackTrace.current);

    final entry = logger.events('bloc.error').single;
    expect(entry.level.name, 'error');
    expect(entry.message, contains('cubit boom'));
    expect(entry.data['bloc'], contains('_TestCubit'));
    expect(entry.data['stack'], contains('logging_bloc_observer_test.dart'));
    await cubit.close();
  });
}

final class _TestCubit extends Cubit<int> {
  _TestCubit() : super(0);
}
