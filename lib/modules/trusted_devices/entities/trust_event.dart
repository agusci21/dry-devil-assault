// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:equatable/equatable.dart';

import 'package:dry_devil/modules/trusted_devices/services/pairing_protocol/pairing_domains.dart';

/// Tipo de evento del ciclo de vida de un dispositivo de confianza.
///
/// Los nombres wire son estables y snake_case porque viajan en la API HTTP y
/// en el catálogo remoto. No describen secretos: solo el estado del enlace.
enum TrustEventKind {
  pingSent('ping_sent'),
  pongReceived('pong_received'),
  pingReceived('ping_received'),
  pongSent('pong_sent'),
  paired('paired'),
  unpaired('unpaired'),
  provisioningRequested('provisioning_requested'),
  provisioningPrepared('provisioning_prepared'),
  provisioningRejected('provisioning_rejected'),
  provisioningReceived('provisioning_received'),
  error('error');

  const TrustEventKind(this.wireName);

  /// Nombre estable para JSON, logs y SDUI.
  final String wireName;

  /// Parsea [value] sin lanzar: devuelve `null` si no es un evento conocido.
  static TrustEventKind? tryParse(String value) => switch (value) {
    'ping_sent' => TrustEventKind.pingSent,
    'pong_received' => TrustEventKind.pongReceived,
    'ping_received' => TrustEventKind.pingReceived,
    'pong_sent' => TrustEventKind.pongSent,
    'paired' => TrustEventKind.paired,
    'unpaired' => TrustEventKind.unpaired,
    'provisioning_requested' => TrustEventKind.provisioningRequested,
    'provisioning_prepared' => TrustEventKind.provisioningPrepared,
    'provisioning_rejected' => TrustEventKind.provisioningRejected,
    'provisioning_received' => TrustEventKind.provisioningReceived,
    'error' => TrustEventKind.error,
    _ => null,
  };
}

/// Evento inmutable emitido por el bus en memoria.
///
/// [id] lo asigna el bus de forma incremental; [at] es el instante de emisión.
/// No contiene claves, firmas ni nonces.
final class TrustEvent extends Equatable {
  const TrustEvent({
    required this.id,
    required this.kind,
    required this.deviceId,
    required this.deviceName,
    required this.transport,
    required this.message,
    required this.at,
  });

  /// Contador incremental asignado por el bus.
  final int id;
  final TrustEventKind kind;
  final String deviceId;
  final String deviceName;
  final PairingTransport transport;

  /// Texto informativo para la UI; puede estar vacío.
  final String message;
  final DateTime at;

  /// Serializa el evento a un mapa JSON-like con claves snake_case.
  Map<String, dynamic> toMap() => {
    'id': id,
    'kind': kind.wireName,
    'device_id': deviceId,
    'device_name': deviceName,
    'transport': transport.wireName,
    'message': message,
    'at': at.toUtc().toIso8601String(),
  };

  /// Parsea y valida un evento serializado. Devuelve `null` sin lanzar.
  static TrustEvent? fromMap(Map<String, dynamic> map) {
    final id = map['id'];
    if (id is! int || id < 1) return null;

    final rawKind = map['kind'];
    if (rawKind is! String) return null;
    final kind = TrustEventKind.tryParse(rawKind);
    if (kind == null) return null;

    final deviceId = _readNonEmpty(map['device_id']);
    if (deviceId == null) return null;
    final deviceName = _readNonEmpty(map['device_name']);
    if (deviceName == null) return null;

    final rawTransport = map['transport'];
    if (rawTransport is! String) return null;
    final transport = PairingTransport.tryParse(rawTransport);
    if (transport == null) return null;

    final message = map['message'];
    if (message is! String) return null;

    final rawAt = map['at'];
    if (rawAt is! String) return null;
    final at = DateTime.tryParse(rawAt)?.toUtc();
    if (at == null) return null;

    return TrustEvent(
      id: id,
      kind: kind,
      deviceId: deviceId,
      deviceName: deviceName,
      transport: transport,
      message: message,
      at: at,
    );
  }

  static String? _readNonEmpty(Object? raw) {
    if (raw is! String) return null;
    final value = raw.trim();
    return value.isEmpty ? null : value;
  }

  @override
  List<Object?> get props => [
    id,
    kind,
    deviceId,
    deviceName,
    transport,
    message,
    at,
  ];

  @override
  String toString() =>
      'TrustEvent(id: $id, kind: ${kind.wireName}, '
      'device: $deviceName/$deviceId, transport: ${transport.wireName})';
}
