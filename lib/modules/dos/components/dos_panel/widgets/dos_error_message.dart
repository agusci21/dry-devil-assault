import 'package:dry_devil/core/errors/app_error.dart';

/// Turns a normalized [AppError] into a short, legible Spanish message.
///
/// The raw code stays in the logs; the UI only shows actionable text.
String dosErrorMessage(AppError? error) {
  if (error == null) return 'Ocurrió un error inesperado.';

  switch (error.code) {
    case 'dos_confirmation_required':
      return 'Confirma explícitamente la prueba antes de iniciar.';
    case 'dos_session_already_running':
      return 'Ya hay una prueba DoS en curso. Deténla antes de iniciar otra.';
    case 'dos_high_risk_unacknowledged':
      return 'Debes aceptar el riesgo de la técnica antes de iniciar.';
    case 'dos_no_active_session':
      return 'No hay una prueba activa que detener.';
  }

  return switch (error) {
    NotFound() =>
      'Falta un recurso necesario para esta prueba '
          '(${error.code}).',
    InvalidOperation() =>
      'La operación no es válida en este estado '
          '(${error.code}).',
    CouldNotExecute(:final details) =>
      details == null
          ? 'No se pudo ejecutar la prueba (${error.code}).'
          : 'No se pudo ejecutar la prueba: $details',
    GenericError() || UnexpectedError() =>
      'Error inesperado. Revisa el registro de la aplicación.',
  };
}
