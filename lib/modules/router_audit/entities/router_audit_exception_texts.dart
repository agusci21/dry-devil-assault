import 'package:dry_devil/core/errors/app_error.dart';

/// Textos de UI para los errores normalizados de la auditoría de router.
abstract final class RouterAuditExceptionTexts {
  static const Map<String, String> _texts = {
    'router_gateway_unavailable':
        'No se detectó el gateway de la red. Verificá la conexión.',
    'router_gateway_invalid':
        'El gateway detectado no es una IPv4 privada válida.',
    'router_audit_failed': 'No se pudo completar la auditoría del router.',
    'wordlist_list_failed': 'No se pudieron listar los diccionarios.',
    'wordlist_download_failed': 'No se pudo descargar el diccionario.',
    'wordlist_download_missing':
        'El diccionario se descargó pero no se encontró en la lista.',
    'wordlist_read_failed': 'No se pudo leer el diccionario.',
    'wordlist_too_large':
        'El diccionario es demasiado grande; elegí uno menor.',
    'wordlist_empty': 'El diccionario está vacío.',
    'unexpected_error': 'Ocurrió un error inesperado.',
  };

  /// Texto legible para [error], sin exponer detalles crudos.
  static String textForError(AppError error) {
    return _texts[error.code] ?? _texts['unexpected_error']!;
  }
}
