// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:dry_devil/core/errors/app_error.dart';

/// Mensaje genérico cuando el llamador no aporta contexto.
const String trustedDevicesGenericFallback =
    'No se pudo completar la operación.';

/// Traduce un fallo de confianza a un mensaje humano.
///
/// Nunca usa [AppError.message] crudo: un [CouldNotExecute] puede arrastrar
/// `details` con una excepción de red que no aporta nada al operador. El mapeo
/// es por `code` estable y cae en [fallback] para el resto.
String trustedDevicesErrorMessage(AppError? error, {required String fallback}) {
  return switch (error?.code) {
    'trust_http_unreachable' || 'trusted_ping_failed' =>
      'No se pudo alcanzar al equipo. Verificá que Dry Devil esté abierto, '
          'la red y el puerto 8768.',
    'trust_bt_unreachable' =>
      'No se pudo conectar por Bluetooth. Verificá que el otro equipo esté '
          'encendido y dentro del alcance; si sigue, usá HTTP.',
    'trust_bt_adapter_missing' =>
      'Este equipo no tiene adaptador Bluetooth. Usá HTTP para vincular.',
    'trust_bt_adapter_off' =>
      'Bluetooth está apagado en este equipo. Encendelo desde Ajustes y '
          'reintentá, o usá HTTP.',
    'trust_bt_adapter_blocked' =>
      'Bluetooth está bloqueado en este equipo (rfkill). Desbloquealo desde '
          'el sistema y reintentá, o usá HTTP.',
    'trust_bt_adapter_not_connectable' =>
      'El adaptador Bluetooth no acepta conexiones entrantes. Reactivá '
          'Bluetooth (power/pairable/connectable) y reintentá.',
    'trust_bt_timeout' =>
      'Bluetooth no respondió. Revisá el emparejamiento y la distancia.',
    'trust_bt_invalid_mac' || 'trusted_endpoint_invalid' =>
      'La dirección Bluetooth no es válida. Revisá la MAC.',
    'trusted_device_not_found' => 'El dispositivo ya no está vinculado.',
    'trust_unauthorized' =>
      'La sesión local de confianza no está autorizada. Reintentá.',
    _ => fallback.isEmpty ? trustedDevicesGenericFallback : fallback,
  };
}
