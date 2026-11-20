// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:equatable/equatable.dart';

/// Transporte por el que se alcanza a un dispositivo de confianza.
///
/// NFC se sumará como valor cuando exista ese transporte; no se agrega ahora.
enum TrustTransport { http, bluetooth }

/// Dispositivo aceptado explícitamente por el operador.
///
/// El fingerprint identifica la identidad del par; no contiene secretos.
final class TrustedDevice extends Equatable {
  const TrustedDevice({
    required this.id,
    required this.deviceId,
    required this.label,
    required this.fingerprint,
    required this.transport,
    required this.pairedAt,
    required this.lastSeenAt,
    this.address,
    this.port,
  });

  /// Clave local del dispositivo.
  final String id;
  final String deviceId;
  final String label;
  final String fingerprint;
  final TrustTransport transport;
  final DateTime pairedAt;
  final DateTime lastSeenAt;

  /// Host/IP para HTTP o dirección del adaptador para Bluetooth.
  final String? address;
  final int? port;

  @override
  List<Object?> get props => [
    id,
    deviceId,
    label,
    fingerprint,
    transport,
    pairedAt,
    lastSeenAt,
    address,
    port,
  ];
}
