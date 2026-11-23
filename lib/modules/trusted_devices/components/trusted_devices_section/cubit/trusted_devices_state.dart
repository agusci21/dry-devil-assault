// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:equatable/equatable.dart';

import 'package:dry_devil/modules/trusted_devices/entities/bt_peer.dart';
import 'package:dry_devil/modules/trusted_devices/entities/pairing_session.dart';
import 'package:dry_devil/modules/trusted_devices/entities/public_identity.dart';
import 'package:dry_devil/modules/trusted_devices/entities/trust_event.dart';
import 'package:dry_devil/modules/trusted_devices/entities/trust_provisioning_views.dart';
import 'package:dry_devil/modules/trusted_devices/entities/trust_transport_info.dart';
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
    this.transportInfo,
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
    this.bluetoothPeers = const <BtPeer>[],
    this.bluetoothPeersLoading = false,
    this.bluetoothPeersError,
    this.provisioningPending = const <ProvisioningPendingView>[],
    this.provisioningOutgoing,
    this.provisioningApply,
    this.provisioningPaused = false,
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

  /// Estado del servidor/transporte local; `null` si aún no se pudo leer.
  final TrustTransportInfo? transportInfo;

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

  /// Pares Bluetooth conocidos/descubiertos por BlueZ.
  final List<BtPeer> bluetoothPeers;

  /// Verdadero mientras se lista o escanea Bluetooth.
  final bool bluetoothPeersLoading;

  /// Fallo legible del listado BT; `null` si no hay.
  final String? bluetoothPeersError;

  /// Pedidos de aprovisionamiento que esperan decisión local.
  final List<ProvisioningPendingView> provisioningPending;

  /// Pedido saliente que se está consultando/aplicando.
  final ProvisioningRequestView? provisioningOutgoing;

  /// Último resultado local del pedido saliente.
  final ProvisioningApplyView? provisioningApply;

  /// El último intento de aplicar falló; el operador debe reintentar.
  final bool provisioningPaused;

  /// `true` mientras se pide o aprueba un aprovisionamiento.
  bool get provisioningActive =>
      provisioningOutgoing != null || provisioningPending.isNotEmpty;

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

  /// Hay adaptador Bluetooth local con dirección válida.
  bool get hasBluetoothAdapter =>
      (transportInfo?.bluetoothAddress?.isNotEmpty ?? false);

  /// El puente RFCOMM está corriendo.
  bool get bluetoothBridgeRunning => transportInfo?.bluetoothBridge ?? false;

  /// Adaptador encendido según BlueZ.
  bool get bluetoothPowered => transportInfo?.bluetoothPowered ?? true;

  /// Adaptador acepta conexiones entrantes.
  bool get bluetoothConnectable => transportInfo?.bluetoothConnectable ?? true;

  /// `rfkill` bloquea Bluetooth en este equipo.
  bool get bluetoothBlocked => transportInfo?.bluetoothBlocked ?? false;

  /// El formulario puede ofrecer Bluetooth: MAC local, puente, adaptador
  /// encendido, connectable y sin bloqueo de rfkill.
  bool get bluetoothAvailable =>
      hasBluetoothAdapter &&
      bluetoothBridgeRunning &&
      bluetoothPowered &&
      bluetoothConnectable &&
      !bluetoothBlocked;

  /// Formulario mínimo para iniciar un pareo.
  ///
  /// Bluetooth no se valida acá: el adaptador/bridge local es un requisito de
  /// ejecución, no del formulario. El pareo se puede iniciar y, si falta algo,
  /// el daemon devuelve el error tipado en ese momento. Así el operador puede
  /// seguir usando HTTP o intentar BT sin quedar bloqueado por la detección
  /// local.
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
    Object? transportInfo = _unset,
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
    List<BtPeer>? bluetoothPeers,
    bool? bluetoothPeersLoading,
    Object? bluetoothPeersError = _unset,
    List<ProvisioningPendingView>? provisioningPending,
    Object? provisioningOutgoing = _unset,
    Object? provisioningApply = _unset,
    bool? provisioningPaused,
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
      transportInfo: identical(transportInfo, _unset)
          ? this.transportInfo
          : transportInfo as TrustTransportInfo?,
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
      bluetoothPeers: bluetoothPeers ?? this.bluetoothPeers,
      bluetoothPeersLoading:
          bluetoothPeersLoading ?? this.bluetoothPeersLoading,
      bluetoothPeersError: identical(bluetoothPeersError, _unset)
          ? this.bluetoothPeersError
          : bluetoothPeersError as String?,
      provisioningPending: provisioningPending ?? this.provisioningPending,
      provisioningOutgoing: identical(provisioningOutgoing, _unset)
          ? this.provisioningOutgoing
          : provisioningOutgoing as ProvisioningRequestView?,
      provisioningApply: identical(provisioningApply, _unset)
          ? this.provisioningApply
          : provisioningApply as ProvisioningApplyView?,
      provisioningPaused: provisioningPaused ?? this.provisioningPaused,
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
    transportInfo,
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
    Object.hashAll(bluetoothPeers),
    bluetoothPeersLoading,
    bluetoothPeersError,
    Object.hashAll(provisioningPending),
    provisioningOutgoing,
    provisioningApply,
    provisioningPaused,
  ];
}
