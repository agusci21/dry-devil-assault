import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:dry_devil/core/logging/i_app_logger.dart';

/// Bloc observer that writes uncaught Cubit errors to the audit log.
///
/// State transitions stay out of the default log (too noisy on a kiosk); the
/// observer only records lifecycle at `debug` level and errors at `error`.
final class LoggingBlocObserver extends BlocObserver {
  LoggingBlocObserver({required IAppLogger logger}) : _logger = logger;

  final IAppLogger _logger;

  @override
  void onCreate(BlocBase<dynamic> bloc) {
    _logger.debug(
      'bloc.create',
      'Cubit creado.',
      data: <String, Object?>{'bloc': '${bloc.runtimeType}'},
    );
    super.onCreate(bloc);
  }

  @override
  void onClose(BlocBase<dynamic> bloc) {
    _logger.debug(
      'bloc.close',
      'Cubit cerrado.',
      data: <String, Object?>{'bloc': '${bloc.runtimeType}'},
    );
    super.onClose(bloc);
  }

  @override
  void onError(
    BlocBase<dynamic> bloc,
    Object error,
    StackTrace stackTrace,
  ) {
    _logger.error(
      'bloc.error',
      '$error',
      data: <String, Object?>{
        'bloc': '${bloc.runtimeType}',
        'stack': '$stackTrace',
      },
    );
    super.onError(bloc, error, stackTrace);
  }
}
