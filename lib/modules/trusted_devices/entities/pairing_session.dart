// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:equatable/equatable.dart';

import 'package:dry_devil/modules/trusted_devices/entities/trusted_endpoint.dart';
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
  ];

  @override
  String toString() =>
      'PairingSession(pairingId: $pairingId, role: ${role.wireName}, '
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
  ];

  @override
  String toString() =>
      'PairingSessionView(pairingId: $pairingId, role: ${role.wireName}, '
      'phase: ${phase.wireName}, peer: $peerName/$peerDeviceId, sas: $sas, '
      'localConfirmed: $localConfirmed, remoteConfirmed: $remoteConfirmed)';
}
