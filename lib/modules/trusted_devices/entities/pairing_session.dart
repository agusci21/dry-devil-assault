// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';

import 'package:equatable/equatable.dart';

import 'package:dry_devil/modules/trusted_devices/entities/trusted_endpoint.dart';
import 'package:dry_devil/modules/trusted_devices/entities/trusted_device.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_protocol/pairing_domains.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_protocol/pairing_role.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_protocol/pairing_transcript.dart';

/// Fase de una sesión de pareo dentro de la state machine en memoria.
///
/// El iniciador y el respondedor recorren las mismas fases desde lados
/// opuestos: cada uno confirma localmente primero y luego espera la
/// confirmación del peer. Ninguna fase intermedia es terminal.
enum PairingPhase {
  requested('requested'),
  awaitingLocalConfirm('awaiting_local_confirm'),
  awaitingRemoteConfirm('awaiting_remote_confirm'),
  confirmed('confirmed'),
  rejected('rejected'),
  cancelled('cancelled'),
  expired('expired'),
  failed('failed');

  const PairingPhase(this.wireName);

  /// Nombre estable para logs, catálogo y SDUI.
  final String wireName;

  /// Una sesión terminal ya no cambia de fase salvo por una acción explícita
  /// del operador sobre otra sesión.
  bool get isTerminal => switch (this) {
    PairingPhase.confirmed ||
    PairingPhase.rejected ||
    PairingPhase.cancelled ||
    PairingPhase.expired ||
    PairingPhase.failed => true,
    PairingPhase.requested ||
    PairingPhase.awaitingLocalConfirm ||
    PairingPhase.awaitingRemoteConfirm => false,
  };

  /// Parsea [value] sin lanzar: devuelve `null` si no es una fase conocida.
  static PairingPhase? tryParse(String value) => switch (value) {
    'requested' => PairingPhase.requested,
    'awaiting_local_confirm' => PairingPhase.awaitingLocalConfirm,
    'awaiting_remote_confirm' => PairingPhase.awaitingRemoteConfirm,
    'confirmed' => PairingPhase.confirmed,
    'rejected' => PairingPhase.rejected,
    'cancelled' => PairingPhase.cancelled,
    'expired' => PairingPhase.expired,
    'failed' => PairingPhase.failed,
    _ => null,
  };
}

/// Sesión de pareo completa, solo para uso interno del registro.
///
/// Contiene claves públicas y nonces, nunca semillas privadas. La vista que
/// sale del registro es [PairingSessionView]; esta entidad no debe entrar a la
/// UI ni al catálogo remoto.
final class PairingSession extends Equatable {
  PairingSession({
    required this.pairingId,
    required this.role,
    required this.phase,
    required this.transport,
    required this.localDeviceId,
    required this.localName,
    required List<int> localPublicKey,
    required List<int> localNonce,
    required List<TrustedEndpoint> localEndpoints,
    required this.localFingerprint,
    required this.peerDeviceId,
    required this.peerName,
    required List<int> peerPublicKey,
    required this.peerFingerprint,
    required List<int> peerNonce,
    required List<TrustedEndpoint> peerEndpoints,
    required this.sas,
    required this.transcript,
    required this.requestEndpoint,
    required this.localConfirmed,
    required this.remoteConfirmed,
    required List<int>? localConfirmSignature,
    required List<int>? remoteConfirmSignature,
    required this.createdAt,
    required this.expiresAt,
    required this.lastError,
    this.peerRole = TrustedDeviceRole.peer,
  }) : localPublicKey = List<int>.unmodifiable(localPublicKey),
       localNonce = List<int>.unmodifiable(localNonce),
       localEndpoints = List<TrustedEndpoint>.unmodifiable(localEndpoints),
       peerPublicKey = List<int>.unmodifiable(peerPublicKey),
       peerNonce = List<int>.unmodifiable(peerNonce),
       peerEndpoints = List<TrustedEndpoint>.unmodifiable(peerEndpoints),
       localConfirmSignature = localConfirmSignature == null
           ? null
           : List<int>.unmodifiable(localConfirmSignature),
       remoteConfirmSignature = remoteConfirmSignature == null
           ? null
           : List<int>.unmodifiable(remoteConfirmSignature);

  final String pairingId;
  final PairingRole role;
  final PairingPhase phase;

  /// Transporte canónico del pareo (el mismo que viaja en el transcript).
  final PairingTransport transport;

  final String localDeviceId;
  final String localName;

  /// Clave pública Ed25519 local (32 bytes).
  final List<int> localPublicKey;

  /// Nonce local de 32 bytes.
  final List<int> localNonce;
  final List<TrustedEndpoint> localEndpoints;

  /// SHA-256 hex lowercase de [localPublicKey].
  final String localFingerprint;

  final String peerDeviceId;
  final String peerName;

  /// Clave pública Ed25519 del peer (32 bytes).
  final List<int> peerPublicKey;
  final String peerFingerprint;

  /// Nonce de 32 bytes generado por el peer.
  final List<int> peerNonce;
  final List<TrustedEndpoint> peerEndpoints;

  /// Código de comparación de 6 dígitos.
  final String sas;

  /// Transcript canónico que ambos lados firman en las siguientes fases.
  final PairingTranscript transcript;

  /// Endpoint usado por el iniciador para enviar el request; el respondedor
  /// puede no conocerlo todavía.
  final TrustedEndpoint? requestEndpoint;

  final bool localConfirmed;
  final bool remoteConfirmed;
  final List<int>? localConfirmSignature;
  final List<int>? remoteConfirmSignature;
  final DateTime createdAt;
  final DateTime expiresAt;
  final String? lastError;

  /// Rol declarado por el peer al iniciar el pareo. Default [peer].
  final TrustedDeviceRole peerRole;

  static const Object _unset = Object();

  /// Devuelve una copia con los campos indicados.
  ///
  /// Los parámetros anulables usan un centinela: omitirlos conserva el valor
  /// actual y pasar `null` lo limpia.
  PairingSession copyWith({
    PairingPhase? phase,
    bool? localConfirmed,
    bool? remoteConfirmed,
    Object? localConfirmSignature = _unset,
    Object? remoteConfirmSignature = _unset,
    Object? lastError = _unset,
  }) => PairingSession(
    pairingId: pairingId,
    role: role,
    phase: phase ?? this.phase,
    transport: transport,
    localDeviceId: localDeviceId,
    localName: localName,
    localPublicKey: localPublicKey,
    localNonce: localNonce,
    localEndpoints: localEndpoints,
    localFingerprint: localFingerprint,
    peerDeviceId: peerDeviceId,
    peerName: peerName,
    peerPublicKey: peerPublicKey,
    peerFingerprint: peerFingerprint,
    peerNonce: peerNonce,
    peerEndpoints: peerEndpoints,
    sas: sas,
    transcript: transcript,
    requestEndpoint: requestEndpoint,
    localConfirmed: localConfirmed ?? this.localConfirmed,
    remoteConfirmed: remoteConfirmed ?? this.remoteConfirmed,
    localConfirmSignature: identical(localConfirmSignature, _unset)
        ? this.localConfirmSignature
        : localConfirmSignature as List<int>?,
    remoteConfirmSignature: identical(remoteConfirmSignature, _unset)
        ? this.remoteConfirmSignature
        : remoteConfirmSignature as List<int>?,
    createdAt: createdAt,
    expiresAt: expiresAt,
    lastError: identical(lastError, _unset)
        ? this.lastError
        : lastError as String?,
    peerRole: peerRole,
  );

  /// Vista pública de esta sesión, sin claves públicas ni nonces.
  PairingSessionView toView() => PairingSessionView.fromSession(this);

  @override
  List<Object?> get props => [
    pairingId,
    role,
    phase,
    transport,
    localDeviceId,
    localName,
    localPublicKey,
    localNonce,
    localEndpoints,
    localFingerprint,
    peerDeviceId,
    peerName,
    peerPublicKey,
    peerFingerprint,
    peerNonce,
    peerEndpoints,
    sas,
    transcript,
    requestEndpoint,
    localConfirmed,
    remoteConfirmed,
    localConfirmSignature,
    remoteConfirmSignature,
    createdAt,
    expiresAt,
    lastError,
    peerRole,
  ];

  @override
  String toString() =>
      'PairingSession(pairingId: $pairingId, role: ${role.wireName}, '
      'peerRole: ${peerRole.wireName}, '
      'phase: ${phase.wireName}, peer: $peerDeviceId, sas: $sas, '
      'localConfirmed: $localConfirmed, remoteConfirmed: $remoteConfirmed)';
}

/// Vista de una sesión de pareo apta para UI, catálogo y SDUI.
///
/// Expone identificadores, huellas y estado, más la clave pública del peer
/// (necesaria para que el caso de uso guarde su identidad). No incluye nonces,
/// firmas ni el transcript.
final class PairingSessionView extends Equatable {
  PairingSessionView({
    required this.pairingId,
    required this.role,
    required this.phase,
    required this.transport,
    required this.localDeviceId,
    required this.localName,
    required this.localFingerprint,
    required this.peerDeviceId,
    required this.peerName,
    required this.peerFingerprint,
    required this.sas,
    required this.localConfirmed,
    required this.remoteConfirmed,
    required this.createdAt,
    required this.expiresAt,
    required this.lastError,
    required List<int> peerPublicKey,
    required List<TrustedEndpoint> peerEndpoints,
    this.requestEndpoint,
    this.peerRole = TrustedDeviceRole.peer,
  }) : peerPublicKey = List<int>.unmodifiable(peerPublicKey),
       peerEndpoints = List<TrustedEndpoint>.unmodifiable(peerEndpoints);

  /// Construye la vista a partir de la sesión interna.
  factory PairingSessionView.fromSession(PairingSession session) =>
      PairingSessionView(
        pairingId: session.pairingId,
        role: session.role,
        phase: session.phase,
        transport: session.transport,
        localDeviceId: session.localDeviceId,
        localName: session.localName,
        localFingerprint: session.localFingerprint,
        peerDeviceId: session.peerDeviceId,
        peerName: session.peerName,
        peerFingerprint: session.peerFingerprint,
        sas: session.sas,
        localConfirmed: session.localConfirmed,
        remoteConfirmed: session.remoteConfirmed,
        createdAt: session.createdAt,
        expiresAt: session.expiresAt,
        lastError: session.lastError,
        peerPublicKey: session.peerPublicKey,
        peerEndpoints: session.peerEndpoints,
        requestEndpoint: session.requestEndpoint,
        peerRole: session.peerRole,
      );

  final String pairingId;
  final PairingRole role;
  final PairingPhase phase;
  final PairingTransport transport;
  final String localDeviceId;
  final String localName;
  final String localFingerprint;
  final String peerDeviceId;
  final String peerName;
  final String peerFingerprint;

  /// Clave pública Ed25519 del peer (32 bytes).
  final List<int> peerPublicKey;

  /// Código de 6 dígitos que el operador compara en ambos equipos.
  final String sas;
  final bool localConfirmed;
  final bool remoteConfirmed;
  final DateTime createdAt;
  final DateTime expiresAt;
  final String? lastError;
  final List<TrustedEndpoint> peerEndpoints;

  /// Endpoint usado por el iniciador para enviar el request.
  ///
  /// Es el host/IP que el operador eligió para iniciar el pareo. El
  /// respondedor puede no conocerlo y queda `null`.
  final TrustedEndpoint? requestEndpoint;

  /// Rol declarado por el peer. Default [TrustedDeviceRole.peer] para peers
  /// viejos que no enviaron el campo.
  final TrustedDeviceRole peerRole;

  static const int _publicKeyLength = 32;
  static final RegExp _sasPattern = RegExp(r'^\d{6}$');

  /// Serializa la vista a un mapa JSON-like con claves snake_case.
  ///
  /// La clave pública del peer va en base64. Nunca se serializan nonces,
  /// firmas ni el transcript: esta vista no los contiene.
  Map<String, dynamic> toMap() => {
    'pairing_id': pairingId,
    'role': role.wireName,
    'phase': phase.wireName,
    'transport': transport.wireName,
    'local_device_id': localDeviceId,
    'local_name': localName,
    'local_fingerprint': localFingerprint,
    'peer_device_id': peerDeviceId,
    'peer_name': peerName,
    'peer_fingerprint': peerFingerprint,
    'peer_public_key': base64Encode(peerPublicKey),
    'sas': sas,
    'local_confirmed': localConfirmed,
    'remote_confirmed': remoteConfirmed,
    'created_at': createdAt.toUtc().toIso8601String(),
    'expires_at': expiresAt.toUtc().toIso8601String(),
    if (lastError != null) 'last_error': lastError,
    'peer_endpoints': [for (final endpoint in peerEndpoints) endpoint.toMap()],
    if (requestEndpoint != null) 'request_endpoint': requestEndpoint!.toMap(),
    'peer_role': peerRole.wireName,
  };

  /// Parsea y valida una vista serializada.
  ///
  /// Devuelve `null` ante cualquier dato inconsistente, sin lanzar: IDs
  /// vacíos, rol/fase/transporte desconocidos, SAS que no sea de 6 dígitos,
  /// clave pública que no sea base64 de 32 bytes, booleanos o fechas
  /// inválidas, o un endpoint que no mapea. `last_error` es opcional y
  /// `peer_endpoints` ausente equivale a lista vacía. `peer_role` ausente
  /// equivale a `peer`; si viene y no parsea, la vista es inválida.
  static PairingSessionView? fromMap(Map<String, dynamic> map) {
    final pairingId = _readNonEmpty(map['pairing_id']);
    if (pairingId == null) return null;

    final rawRole = map['role'];
    if (rawRole is! String) return null;
    final role = PairingRole.tryParse(rawRole);
    if (role == null) return null;

    final rawPhase = map['phase'];
    if (rawPhase is! String) return null;
    final phase = PairingPhase.tryParse(rawPhase);
    if (phase == null) return null;

    final rawTransport = map['transport'];
    if (rawTransport is! String) return null;
    final transport = PairingTransport.tryParse(rawTransport);
    if (transport == null) return null;

    final localDeviceId = _readNonEmpty(map['local_device_id']);
    if (localDeviceId == null) return null;
    final localName = _readText(map['local_name']);
    if (localName == null) return null;
    final localFingerprint = _readNonEmpty(map['local_fingerprint']);
    if (localFingerprint == null) return null;

    final peerDeviceId = _readNonEmpty(map['peer_device_id']);
    if (peerDeviceId == null) return null;
    final peerName = _readText(map['peer_name']);
    if (peerName == null) return null;
    final peerFingerprint = _readNonEmpty(map['peer_fingerprint']);
    if (peerFingerprint == null) return null;

    final peerPublicKey = _readPublicKey(map['peer_public_key']);
    if (peerPublicKey == null) return null;

    final rawSas = map['sas'];
    if (rawSas is! String || !_sasPattern.hasMatch(rawSas)) return null;

    final localConfirmed = map['local_confirmed'];
    if (localConfirmed is! bool) return null;
    final remoteConfirmed = map['remote_confirmed'];
    if (remoteConfirmed is! bool) return null;

    final createdAt = _readDate(map['created_at']);
    if (createdAt == null) return null;
    final expiresAt = _readDate(map['expires_at']);
    if (expiresAt == null) return null;

    final rawLastError = map['last_error'];
    String? lastError;
    if (rawLastError != null) {
      if (rawLastError is! String) return null;
      lastError = rawLastError;
    }

    final peerEndpoints = _readEndpoints(map['peer_endpoints']);
    if (peerEndpoints == null) return null;

    final requestEndpoint = _readEndpoint(map['request_endpoint']);
    if (map['request_endpoint'] != null && requestEndpoint == null) {
      return null;
    }

    final rawPeerRole = map['peer_role'];
    TrustedDeviceRole peerRole = TrustedDeviceRole.peer;
    if (rawPeerRole != null) {
      if (rawPeerRole is! String) return null;
      final parsed = TrustedDeviceRole.tryParse(rawPeerRole.trim());
      if (parsed == null) return null;
      peerRole = parsed;
    }

    return PairingSessionView(
      pairingId: pairingId,
      role: role,
      phase: phase,
      transport: transport,
      localDeviceId: localDeviceId,
      localName: localName,
      localFingerprint: localFingerprint,
      peerDeviceId: peerDeviceId,
      peerName: peerName,
      peerFingerprint: peerFingerprint,
      peerPublicKey: peerPublicKey,
      sas: rawSas,
      localConfirmed: localConfirmed,
      remoteConfirmed: remoteConfirmed,
      createdAt: createdAt,
      expiresAt: expiresAt,
      lastError: lastError,
      peerEndpoints: peerEndpoints,
      requestEndpoint: requestEndpoint,
      peerRole: peerRole,
    );
  }

  static String? _readNonEmpty(Object? raw) {
    if (raw is! String) return null;
    final value = raw.trim();
    return value.isEmpty ? null : value;
  }

  static String? _readText(Object? raw) => raw is String ? raw : null;

  static DateTime? _readDate(Object? raw) {
    if (raw is! String) return null;
    return DateTime.tryParse(raw)?.toUtc();
  }

  static List<int>? _readPublicKey(Object? raw) {
    if (raw is! String) return null;
    try {
      final bytes = base64Decode(raw);
      return bytes.length == _publicKeyLength ? bytes : null;
    } on FormatException {
      return null;
    }
  }

  /// Lista vacía si el campo falta; `null` si está presente y es inválido.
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

  /// Un endpoint opcional; `null` si falta o es inválido.
  static TrustedEndpoint? _readEndpoint(Object? raw) {
    if (raw == null) return null;
    if (raw is! Map) return null;
    return TrustedEndpoint.fromMap({
      for (final entry in raw.entries) '${entry.key}': entry.value,
    }).valueOrNull;
  }

  @override
  List<Object?> get props => [
    pairingId,
    role,
    phase,
    transport,
    localDeviceId,
    localName,
    localFingerprint,
    peerDeviceId,
    peerName,
    peerFingerprint,
    peerPublicKey,
    sas,
    localConfirmed,
    remoteConfirmed,
    createdAt,
    expiresAt,
    lastError,
    peerEndpoints,
    requestEndpoint,
    peerRole,
  ];

  @override
  String toString() =>
      'PairingSessionView(pairingId: $pairingId, role: ${role.wireName}, '
      'peerRole: ${peerRole.wireName}, '
      'phase: ${phase.wireName}, peer: $peerName/$peerDeviceId, sas: $sas, '
      'localConfirmed: $localConfirmed, remoteConfirmed: $remoteConfirmed)';
}
