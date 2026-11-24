// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';

import 'package:equatable/equatable.dart';

import 'package:dry_devil/modules/trusted_devices/entities/trusted_endpoint.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_protocol/pairing_domains.dart';

/// Transporte por el que se alcanza a un dispositivo de confianza.
///
/// NFC se sumará como valor cuando exista ese transporte; no se agrega ahora.
enum TrustTransport { http, bluetooth }

/// Rol declarado por el par al vincularse.
///
/// [peer] es un Dry Devil completo; [client] es un cliente que solo consume
/// las operaciones de confianza (por ejemplo, la app companion). El rol no
/// participa del SAS ni del transcript: es metadato para la UI y las reglas de
/// presentación. Un peer viejo que no envía el campo se interpreta como [peer].
enum TrustedDeviceRole {
  peer('peer'),
  client('client');

  const TrustedDeviceRole(this.wireName);

  /// Nombre estable que viaja en los sobres de pareo.
  final String wireName;

  /// Parsea [value] sin lanzar: devuelve `null` si no es un rol conocido.
  static TrustedDeviceRole? tryParse(String value) => switch (value) {
    'peer' => TrustedDeviceRole.peer,
    'client' => TrustedDeviceRole.client,
    _ => null,
  };
}

/// Dispositivo aceptado explícitamente por el operador.
///
/// El fingerprint identifica la identidad del par; no contiene secretos. La
/// clave pública tampoco es secreta: permite verificar firmas del par.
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
    this.publicKey = const <int>[],
    this.endpoints = const <TrustedEndpoint>[],
    this.lastTransport,
    this.role = TrustedDeviceRole.peer,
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

  /// Clave pública Ed25519 del par (32 bytes). Vacía si no se conoce.
  final List<int> publicKey;

  /// Direcciones por las que se puede alcanzar al par.
  final List<TrustedEndpoint> endpoints;

  /// Transporte real por el que se completó el pareo, si se conoce.
  final PairingTransport? lastTransport;

  /// Rol que el par declaró al vincularse. Default [TrustedDeviceRole.peer].
  final TrustedDeviceRole role;

  static const int _publicKeyLength = 32;
  static const int _fingerprintLength = 64;
  static final RegExp _hexPattern = RegExp(r'^[0-9a-fA-F]+$');

  /// Serializa el dispositivo a un mapa JSON-like para la caja `trusted_devices`.
  ///
  /// [publicKey] siempre se escribe (base64, vacío si no se conoce) y
  /// [endpoints] siempre es una lista. Los opcionales se omiten si son `null`.
  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'device_id': deviceId,
      'label': label,
      'fingerprint': fingerprint,
      'transport': transport.name,
      'paired_at': pairedAt.toUtc().toIso8601String(),
      'last_seen_at': lastSeenAt.toUtc().toIso8601String(),
      if (address != null) 'address': address,
      if (port != null) 'port': port,
      'public_key': base64Encode(publicKey),
      'endpoints': [for (final endpoint in endpoints) endpoint.toMap()],
      if (lastTransport != null) 'last_transport': lastTransport!.wireName,
      'role': role.wireName,
    };
  }

  /// Parsea y valida un documento de la caja.
  ///
  /// Devuelve `null` ante cualquier dato inconsistente (el repositorio ignora
  /// documentos corruptos, sin lanzar). Un documento sin los campos nuevos
  /// (`public_key`, `endpoints`, `last_transport`, `role`) sigue siendo válido:
  /// la clave pública queda vacía, los endpoints vacíos, el último transporte
  /// desconocido y el rol `peer`. Si falta `id` se usa `device_id` (y si falta
  /// `label`, también); si faltan `address`/`port` se derivan del primer
  /// endpoint HTTP. Un `role` presente pero desconocido invalida el documento.
  static TrustedDevice? fromMap(Map<String, dynamic> map) {
    final deviceId = _readNonEmpty(map['device_id']);
    if (deviceId == null) return null;

    final id = _readNonEmpty(map['id']) ?? deviceId;

    final rawFingerprint = _readNonEmpty(map['fingerprint']);
    if (rawFingerprint == null ||
        rawFingerprint.length != _fingerprintLength ||
        !_hexPattern.hasMatch(rawFingerprint)) {
      return null;
    }
    final fingerprint = rawFingerprint.toLowerCase();

    final transport = _readTransport(map['transport']);
    if (transport == null) return null;

    final pairedAt = _readDate(map['paired_at']);
    if (pairedAt == null) return null;
    final lastSeenAt = _readDate(map['last_seen_at']);
    if (lastSeenAt == null) return null;

    final publicKey = _readPublicKey(map['public_key']);
    if (publicKey == null) return null;

    final endpoints = _readEndpoints(map['endpoints']);
    if (endpoints == null) return null;

    final rawLastTransport = map['last_transport'];
    final lastTransport = _readLastTransport(rawLastTransport);
    if (rawLastTransport != null && lastTransport == null) return null;

    final rawRole = map['role'];
    TrustedDeviceRole role = TrustedDeviceRole.peer;
    if (rawRole != null) {
      if (rawRole is! String) return null;
      final parsed = TrustedDeviceRole.tryParse(rawRole.trim());
      if (parsed == null) return null;
      role = parsed;
    }

    final rawAddress = map['address'];
    final address = _readNonEmpty(rawAddress);
    if (rawAddress != null && address == null) return null;
    final rawPort = map['port'];
    if (rawPort != null && !_isPort(rawPort)) return null;

    final fallbackEndpoint = _preferredHttpEndpoint(endpoints);

    return TrustedDevice(
      id: id,
      deviceId: deviceId,
      label: _readNonEmpty(map['label']) ?? deviceId,
      fingerprint: fingerprint,
      transport: transport,
      pairedAt: pairedAt,
      lastSeenAt: lastSeenAt,
      address: address ?? fallbackEndpoint?.host,
      port: rawPort == null ? fallbackEndpoint?.port : rawPort as int,
      publicKey: publicKey,
      endpoints: endpoints,
      lastTransport: lastTransport,
      role: role,
    );
  }

  /// Elige un endpoint HTTP de forma determinista cuando faltan `address`/`port`.
  ///
  /// Prefiere el puerto documentado del servidor de confianza; si no hay,
  /// ordena por menor `priority`, luego `lastOkAt` más reciente y finalmente
  /// host/puerto. Nunca toma el primero de la lista por azar.
  static TrustedEndpoint? _preferredHttpEndpoint(
    List<TrustedEndpoint> endpoints,
  ) {
    final http = <TrustedEndpoint>[
      for (final endpoint in endpoints)
        if (endpoint.transport == PairingTransport.http) endpoint,
    ];
    if (http.isEmpty) return null;
    final trustPort = <TrustedEndpoint>[
      for (final endpoint in http)
        if (endpoint.port == TrustedEndpoint.defaultTrustPort) endpoint,
    ];
    final pool = trustPort.isEmpty ? http : trustPort;
    pool.sort(_compareFallbackEndpoints);
    return pool.first;
  }

  static int _compareFallbackEndpoints(
    TrustedEndpoint left,
    TrustedEndpoint right,
  ) {
    final leftPriority = left.priority;
    final rightPriority = right.priority;
    if (leftPriority != rightPriority) {
      if (leftPriority == null) return 1;
      if (rightPriority == null) return -1;
      final byPriority = leftPriority.compareTo(rightPriority);
      if (byPriority != 0) return byPriority;
    }

    final leftOk = left.lastOkAt;
    final rightOk = right.lastOkAt;
    if (leftOk != rightOk) {
      if (leftOk == null) return 1;
      if (rightOk == null) return -1;
      final byOk = rightOk.compareTo(leftOk);
      if (byOk != 0) return byOk;
    }

    final byHost = left.host.compareTo(right.host);
    if (byHost != 0) return byHost;
    return (left.port ?? 0).compareTo(right.port ?? 0);
  }

  static String? _readNonEmpty(Object? raw) {
    if (raw is! String) return null;
    final value = raw.trim();
    return value.isEmpty ? null : value;
  }

  static TrustTransport? _readTransport(Object? raw) {
    if (raw is! String) return null;
    return switch (raw.trim()) {
      'http' => TrustTransport.http,
      'bluetooth' => TrustTransport.bluetooth,
      _ => null,
    };
  }

  static DateTime? _readDate(Object? raw) {
    if (raw is! String) return null;
    final value = DateTime.tryParse(raw);
    return value?.toUtc();
  }

  static bool _isPort(Object? raw) => raw is int && raw >= 1 && raw <= 65535;

  /// Vacía si el campo falta; `null` si está presente y es inválido.
  static List<int>? _readPublicKey(Object? raw) {
    if (raw == null) return const <int>[];
    if (raw is! String) return null;
    if (raw.isEmpty) return const <int>[];
    try {
      final bytes = base64Decode(raw);
      return bytes.length == _publicKeyLength ? bytes : null;
    } on FormatException {
      return null;
    }
  }

  /// Vacía si el campo falta; `null` si está presente y es inválido.
  static List<TrustedEndpoint>? _readEndpoints(Object? raw) {
    if (raw == null) return const <TrustedEndpoint>[];
    if (raw is! List) return null;
    final endpoints = <TrustedEndpoint>[];
    for (final item in raw) {
      if (item is! Map) return null;
      final parsed = TrustedEndpoint.fromMap({
        for (final entry in item.entries) '${entry.key}': entry.value,
      });
      final endpoint = parsed.valueOrNull;
      if (endpoint == null) return null;
      endpoints.add(endpoint);
    }
    return endpoints;
  }

  static PairingTransport? _readLastTransport(Object? raw) {
    if (raw == null) return null;
    if (raw is! String) return null;
    return PairingTransport.tryParse(raw.trim());
  }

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
    publicKey,
    endpoints,
    lastTransport,
    role,
  ];

  @override
  String toString() =>
      'TrustedDevice(id: $id, deviceId: $deviceId, label: $label, '
      'transport: ${transport.name}, endpoints: ${endpoints.length}, '
      'role: ${role.wireName})';
}
