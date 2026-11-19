import 'package:equatable/equatable.dart';

import 'package:dry_devil/modules/sharing/entities/sharing_json.dart';

/// Transporte por el que se alcanza a un peer.
enum SharingTransport { http, bluetooth }

/// Documento de la caja `sharing_peers`.
///
/// No hay autoconxión: el peer se guarda cuando el operador lo elige o cuando
/// recibe un paquete. La libreta solo recuerda el último equipo y su etiqueta.
final class SharingPeer extends Equatable {
  const SharingPeer({
    required this.id,
    required this.deviceId,
    this.deviceLabel = '',
    this.hostname = '',
    this.address,
    this.port,
    this.token,
    this.transport = SharingTransport.http,
    this.tls = false,
    this.protocolVersion = 1,
    this.pairedAt,
    this.lastSeenAt,
    this.trusted = false,
  });

  /// Clave local de la caja.
  final String id;
  final String deviceId;
  final String deviceLabel;
  final String hostname;

  /// Host/IP para HTTP o dirección del adaptador para Bluetooth.
  final String? address;
  final int? port;

  /// Bearer token del control API HTTP del peer, reutilizado para hablar con
  /// su `/execute`. Es un secreto: nunca se registra en logs.
  final String? token;
  final SharingTransport transport;

  /// El listener del peer usa HTTPS/WSS con certificado autofirmado.
  final bool tls;
  final int protocolVersion;
  final DateTime? pairedAt;
  final DateTime? lastSeenAt;

  /// El operador aceptó explícitamente este equipo.
  final bool trusted;

  String get displayLabel {
    final label = deviceLabel.trim();
    if (label.isNotEmpty) return label;
    final host = hostname.trim();
    if (host.isNotEmpty) return host;
    final hostAddress = address?.trim();
    if (hostAddress != null && hostAddress.isNotEmpty) return hostAddress;
    return deviceId;
  }

  Map<String, dynamic> toMap() {
    return {
      'schemaVersion': 1,
      'id': id,
      'deviceId': deviceId,
      'deviceLabel': deviceLabel,
      'hostname': hostname,
      if (address != null) 'address': address,
      if (port != null) 'port': port,
      if (token != null) 'token': token,
      'transport': transport.name,
      'tls': tls,
      'protocolVersion': protocolVersion,
      if (pairedAt != null) 'pairedAt': sharingDateString(pairedAt),
      if (lastSeenAt != null) 'lastSeenAt': sharingDateString(lastSeenAt),
      'trusted': trusted,
    };
  }

  static SharingPeer? fromMap(Object? raw) {
    final map = sharingMap(raw);
    if (map == null) return null;
    final deviceId = sharingString(map['deviceId']);
    final id = sharingString(map['id']) ?? deviceId;
    if (id == null || deviceId == null) return null;
    return SharingPeer(
      id: id,
      deviceId: deviceId,
      deviceLabel: sharingString(map['deviceLabel']) ?? '',
      hostname: sharingString(map['hostname']) ?? '',
      address: sharingString(map['address']),
      port: sharingInt(map['port']),
      token: sharingString(map['token']),
      transport: _transport(map['transport']),
      tls: sharingBool(map['tls']) ?? false,
      protocolVersion: sharingInt(map['protocolVersion']) ?? 1,
      pairedAt: sharingDate(map['pairedAt']),
      lastSeenAt: sharingDate(map['lastSeenAt']),
      trusted: sharingBool(map['trusted']) ?? false,
    );
  }

  @override
  List<Object?> get props => [
    id,
    deviceId,
    deviceLabel,
    hostname,
    address,
    port,
    token,
    transport,
    tls,
    protocolVersion,
    pairedAt,
    lastSeenAt,
    trusted,
  ];

  /// Redacta el token: `Equatable` expondría todos los `props` en `toString`.
  @override
  String toString() =>
      "SharingPeer(id: $id, deviceId: $deviceId, "
      "deviceLabel: '$deviceLabel', address: $address, tls: $tls, "
      "token: '***', trusted: $trusted)";
}

SharingTransport _transport(Object? raw) {
  final name = sharingName(raw);
  for (final value in SharingTransport.values) {
    if (sharingName(value.name) == name) return value;
  }
  return SharingTransport.http;
}
