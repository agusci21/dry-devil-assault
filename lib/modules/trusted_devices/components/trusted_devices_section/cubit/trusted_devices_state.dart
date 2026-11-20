// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:equatable/equatable.dart';

import 'package:dry_devil/modules/trusted_devices/entities/pairing_session.dart';
import 'package:dry_devil/modules/trusted_devices/entities/public_identity.dart';
import 'package:dry_devil/modules/trusted_devices/entities/trust_event.dart';
import 'package:dry_devil/modules/trusted_devices/entities/trusted_device.dart';

/// Estado inmutable de `TrustedDevicesCubit`.
///
/// Guarda solo presentación: identidad local, listas que devuelve el cliente
/// de confianza, formulario de pareo, eventos recientes y el aviso transitorio
/// que consume el shell. Las reglas de pareo viven en el daemon; el cubit
/// únicamente refleja su estado y decide qué acción ofrecer.
final class TrustedDevicesState extends Equatable {
  const TrustedDevicesState({
    this.identity,
    this.devices = const <TrustedDevice>[],
    this.pending = const <PairingSessionView>[],
    this.pairing,
    this.selectedPendingId,
    this.transport = TrustTransport.http,
    this.peerAddress = '',
    this.peerPort = 8768,
    this.busy = false,
    this.daemonAvailable = false,
    this.loaded = false,
    this.error,
    this.notice,
    this.events = const <TrustEvent>[],
    this.banner,
    this.eventCursor,
    this.pingingDeviceId,
  });

  static const Object _unset = Object();

  /// Identidad pública local, una vez leída del daemon.
  final PublicIdentity? identity;

  /// Dispositivos ya vinculados.
  final List<TrustedDevice> devices;

  /// Solicitudes de pareo recibidas que esperan decisión local.
  final List<PairingSessionView> pending;

  /// Sesión de pareo iniciada desde este equipo.
  final PairingSessionView? pairing;

  /// Solicitud pendiente elegida por el operador.
  final String? selectedPendingId;

  final TrustTransport transport;
  final String peerAddress;
  final int peerPort;

  /// Verdadero mientras se ejecuta una acción del operador.
  final bool busy;

  /// Falso cuando `GET /trust/health` no responde.
  final bool daemonAvailable;

  /// Verdadero después del primer intento de carga.
  final bool loaded;

  /// Mensaje listo para mostrar al operador; nunca contiene detalles técnicos.
  final String? error;
  final String? notice;

  /// Eventos más recientes primero; se conservan como máximo 20.
  final List<TrustEvent> events;

  /// Último evento relevante para el banner del shell.
  final TrustEvent? banner;

  /// Mayor id de evento ya recibido, para pedir solo los nuevos.
  final int? eventCursor;

  /// Dispositivo con un ping en curso, para deshabilitar su botón.
  final String? pingingDeviceId;

  /// Sesión activa: la local iniciada o la solicitud pendiente elegida.
  PairingSessionView? get activeSession {
    final local = pairing;
    if (local != null && !local.phase.isTerminal) {
      return local;
    }
    final selected = selectedPending;
    if (selected != null) {
      return selected;
    }
    return pending.isEmpty ? null : pending.first;
  }

  /// Solicitud pendiente elegida explícitamente.
  PairingSessionView? get selectedPending {
    final id = selectedPendingId;
    if (id == null) {
      return null;
    }
    for (final session in pending) {
      if (session.pairingId == id) {
        return session;
      }
    }
    return null;
  }

  /// Compatibilidad con el shell actual: hay una sesión en curso.
  bool get pairingActive => activeSession != null;

  /// Formulario mínimo para iniciar un pareo.
  bool get formValid {
    if (peerAddress.trim().isEmpty) {
      return false;
    }
    if (transport == TrustTransport.http) {
      return peerPort >= 1 && peerPort <= 65535;
    }
    return true;
  }

  bool get canStart => !busy && activeSession == null && formValid;

  bool get canConfirm =>
      !busy && activeSession?.phase == PairingPhase.awaitingLocalConfirm;

  bool get canCancel =>
      !busy && activeSession != null && !activeSession!.phase.isTerminal;

  /// Compatibilidad con el shell actual.
  bool get canPair => canConfirm;

  TrustedDevicesState copyWith({
    Object? identity = _unset,
    List<TrustedDevice>? devices,
    List<PairingSessionView>? pending,
    Object? pairing = _unset,
    Object? selectedPendingId = _unset,
    TrustTransport? transport,
    String? peerAddress,
    int? peerPort,
    bool? busy,
    bool? daemonAvailable,
    bool? loaded,
    Object? error = _unset,
    Object? notice = _unset,
    List<TrustEvent>? events,
    Object? banner = _unset,
    Object? eventCursor = _unset,
    Object? pingingDeviceId = _unset,
  }) {
    return TrustedDevicesState(
      identity: identical(identity, _unset)
          ? this.identity
          : identity as PublicIdentity?,
      devices: devices ?? this.devices,
      pending: pending ?? this.pending,
      pairing: identical(pairing, _unset)
          ? this.pairing
          : pairing as PairingSessionView?,
      selectedPendingId: identical(selectedPendingId, _unset)
          ? this.selectedPendingId
          : selectedPendingId as String?,
      transport: transport ?? this.transport,
      peerAddress: peerAddress ?? this.peerAddress,
      peerPort: peerPort ?? this.peerPort,
      busy: busy ?? this.busy,
      daemonAvailable: daemonAvailable ?? this.daemonAvailable,
      loaded: loaded ?? this.loaded,
      error: identical(error, _unset) ? this.error : error as String?,
      notice: identical(notice, _unset) ? this.notice : notice as String?,
      events: events ?? this.events,
      banner: identical(banner, _unset) ? this.banner : banner as TrustEvent?,
      eventCursor: identical(eventCursor, _unset)
          ? this.eventCursor
          : eventCursor as int?,
      pingingDeviceId: identical(pingingDeviceId, _unset)
          ? this.pingingDeviceId
          : pingingDeviceId as String?,
    );
  }

  @override
  List<Object?> get props => [
    identity,
    Object.hashAll(devices),
    Object.hashAll(pending),
    pairing,
    selectedPendingId,
    transport,
    peerAddress,
    peerPort,
    busy,
    daemonAvailable,
    loaded,
    error,
    notice,
    Object.hashAll(events),
    banner,
    eventCursor,
    pingingDeviceId,
  ];
}
