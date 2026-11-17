// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:dry_devil/core/errors/app_error.dart';

/// Traduce un [AppError] del feature DoS a un texto breve en español.
///
/// Los códigos estables y los `details` de infraestructura se quedan en el
/// registro; la UI local y la SDUI muestran únicamente texto accionable. Es
/// Dart puro para que el daemon headless lo reuse sin Flutter.
String dosErrorMessage(AppError? error) {
  if (error == null) return 'Ocurrió un error inesperado.';

  switch (error.code) {
    case 'dos_confirmation_required':
      return 'Confirma explícitamente la prueba antes de iniciar.';
    case 'dos_session_already_running':
      return 'Ya hay una prueba DoS en curso. Detenla antes de iniciar otra.';
    case 'dos_no_active_session':
      return 'No hay una prueba activa que detener.';
    case 'dos_unknown_technique':
      return 'La técnica elegida no existe.';
    case 'dos_family_pending_backend':
      return 'Esta familia todavía no está implementada.';
    case 'dos_unavailable':
      return 'La técnica no está disponible en este equipo.';
    case 'dos_invalid_target':
      return 'El objetivo no es válido. Revisá la dirección IP.';
    case 'dos_invalid_port':
      return 'El puerto no es válido.';
    case 'dos_invalid_rate':
      return 'La tasa no es válida.';
    case 'dos_invalid_duration':
      return 'La duración no es válida.';
    case 'dos_shutdown':
      return 'La aplicación se está cerrando; no se pudo iniciar la prueba.';
    case 'dos_monitor_enable_failed':
      return 'No se pudo activar el modo monitor. Revisá el adaptador WiFi.';
    case 'dos_monitor_restore_failed':
      return 'No se pudo restaurar la interfaz WiFi al modo normal.';
    case 'dos_invalid_command':
      return 'La configuración generó un comando inválido.';
    case 'dos_start_failed':
      return 'No se pudo iniciar el proceso de la prueba.';
    case 'dos_history_save_failed':
    case 'dos_history_load_failed':
      return 'No se pudo acceder al historial de pruebas.';
  }

  if (error.code.startsWith('dos_invalid_')) {
    return 'Un parámetro de la prueba no es válido. Revisá los valores.';
  }

  return switch (error) {
    NotFound() => 'No se encontró un recurso necesario para esta prueba.',
    InvalidOperation() => 'La operación no es válida en este estado.',
    CouldNotExecute() => 'No se pudo ejecutar la prueba.',
    GenericError() || UnexpectedError() =>
      'Error inesperado. Revisá el registro de la aplicación.',
  };
}
