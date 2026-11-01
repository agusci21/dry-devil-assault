import 'package:dry_devil/core/errors/app_error.dart';

/// Textos humanos (español) para los códigos de error del módulo Bettercap.
///
/// La UI nunca muestra `code` ni detalles crudos: solo el texto asociado. Los
/// detalles (rutas, stderr) quedan en el log.
abstract final class BettercapExceptionTexts {
  static const String fallback = 'Ocurrió un error inesperado';

  static const Map<String, String> texts = {
    // Motor y binario (ERR-01..ERR-21).
    'bettercap_unavailable': 'Bettercap no está instalado',
    'bettercap_version_unsupported': 'Se requiere Bettercap 2.30 o superior',
    'root_required': 'La app debe ejecutarse como root',
    'interfaces_unavailable': 'No hay interfaces de red con IPv4',
    'bettercap_orphan': 'Hay un proceso bettercap en ejecución',
    'engine_orphan': 'Hay un proceso bettercap en ejecución',
    'bettercap_api_port': 'No se pudo reservar un puerto local',
    'bettercap_start': 'Bettercap no pudo iniciarse',
    'engine_start_failed': 'Bettercap no pudo iniciarse',
    'engine_start_timeout': 'Bettercap no respondió a tiempo',
    'bettercap_api_timeout': 'Bettercap no respondió a tiempo',
    'bettercap_api_auth': 'Error de autenticación con el motor',
    'bettercap_api_connection': 'Sin conexión con el motor',
    'bettercap_api_invalid': 'Respuesta inesperada del motor',
    'bettercap_module_rejected': 'El motor rechazó la configuración',
    'bettercap_module_start_failed': 'No se pudo iniciar un módulo del plan',
    'bettercap_command_timeout': 'El comando tardó demasiado',
    'bettercap_events_disconnected': 'Eventos desconectados',
    'bettercap_engine_lost': 'El motor se detuvo inesperadamente',
    'bettercap_restore_failed': 'No se pudo confirmar la restauración ARP',
    'bettercap_capture_dir': 'No se pudo preparar el directorio de captura',
    'history_save_failed': 'No se pudo guardar el historial',
    'export_failed': 'No se pudo exportar eventos',
    'run_failed': 'La ejecución falló',
    'unexpected_error': fallback,

    // Validación del plan (§RF-13).
    'engine_not_ready': 'Inicia el motor antes de ejecutar un plan',
    'targets_empty': 'Selecciona al menos un objetivo',
    'targets_max': 'Máximo 16 objetivos',
    'target_stale': 'Un objetivo ya no está visible',
    'target_duplicate': 'Hay objetivos duplicados',
    'techniques_empty': 'Selecciona al menos una técnica',
    'dns_domain_invalid': 'Dominio no permitido',
    'dns_domains_empty': 'Selecciona al menos un dominio',
    'dns_domains_invalid': 'Máximo 3 dominios permitidos',
    'dns_address_unavailable': 'Elige una dirección válida para DNS',
    'gateway_unavailable':
        'La interfaz no tiene gateway; ARP no está disponible',
    'gateway_missing': 'La interfaz no tiene gateway; ARP no está disponible',
    'proxy_port_busy': 'Puerto ocupado; elige otro',
    'port_busy': 'Puerto ocupado; elige otro',
    'proxy_port_invalid': 'Puerto de proxy no permitido',
    'proxy_same_port': 'Los proxies no pueden usar el mismo puerto',
    'plan_duration_invalid': 'La duración no puede ser negativa',
    'duration_invalid': 'La duración no puede ser negativa',
    'invalid_interface': 'Elige una interfaz válida con IPv4',
  };

  /// Devuelve el texto humano de [code] o el fallback.
  static String textFor(String? code) {
    if (code == null) return fallback;
    return texts[code] ?? fallback;
  }

  /// Devuelve el texto humano de un [AppError].
  static String textForError(AppError error) => textFor(error.code);
}
