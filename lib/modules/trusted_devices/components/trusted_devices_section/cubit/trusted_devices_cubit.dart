// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:dry_devil/modules/trusted_devices/components/trusted_devices_section/cubit/trusted_devices_state.dart';
import 'package:dry_devil/modules/trusted_devices/components/trusted_devices_section/trusted_devices_error_message.dart';
import 'package:dry_devil/modules/trusted_devices/domain/usecases/trusted_devices_client/trusted_devices_client.dart';
import 'package:dry_devil/modules/trusted_devices/entities/bt_peer.dart';
import 'package:dry_devil/modules/trusted_devices/entities/pairing_session.dart';
import 'package:dry_devil/modules/trusted_devices/entities/trust_event.dart';
import 'package:dry_devil/modules/trusted_devices/entities/trust_provisioning_data.dart';
import 'package:dry_devil/modules/trusted_devices/entities/trust_provisioning_views.dart';
import 'package:dry_devil/modules/trusted_devices/entities/trust_transport_info.dart';
import 'package:dry_devil/modules/trusted_devices/entities/trusted_device.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_protocol/pairing_domains.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_protocol/pairing_role.dart';
import 'package:dry_devil/modules/trusted_devices/services/trust_protocol/trust_provisioning_payloads.dart';
import 'package:dry_devil/modules/wifi_client/domain/usecases/load_wifi_status/i_load_wifi_status_use_case.dart';
import 'package:dry_devil/modules/wifi_client/domain/usecases/load_wifi_status/input_output/load_wifi_status/load_wifi_status_input.dart';
import 'package:dry_devil/modules/wifi_client/domain/usecases/load_wifi_status/input_output/load_wifi_status/load_wifi_status_output.dart';
import 'package:dry_devil/modules/wifi_client/domain/usecases/read_wifi_profile_secret/i_read_wifi_profile_secret_use_case.dart';
import 'package:dry_devil/modules/wifi_client/domain/usecases/read_wifi_profile_secret/input_output/read_wifi_profile_secret/read_wifi_profile_secret_input.dart';
import 'package:dry_devil/modules/wifi_client/domain/usecases/read_wifi_profile_secret/input_output/read_wifi_profile_secret/read_wifi_profile_secret_output.dart';
import 'package:dry_devil/modules/wifi_client/entities/wifi_profile_secret.dart';
import 'package:dry_devil/modules/wifi_client/entities/wifi_status.dart';

/// Coordina la UI de dispositivos de confianza contra la API local del daemon.
///
/// Mantiene el estado de presentación, sondea el daemon y traduce cada acción
/// del operador en una llamada a [TrustedDevicesClient]. No ejecuta procesos ni
/// implementa el protocolo de pareo: solo refleja lo que responde el engine.
final class TrustedDevicesCubit extends Cubit<TrustedDevicesState> {
  TrustedDevicesCubit({
    required TrustedDevicesClient client,
    ILoadWifiStatusUseCase? loadWifiStatus,
    IReadWifiProfileSecretUseCase? readWifiProfileSecret,
    Duration pollInterval = const Duration(seconds: 1),
  }) : _client = client,
       _loadWifiStatus = loadWifiStatus,
       _readWifiProfileSecret = readWifiProfileSecret,
       _pollInterval = pollInterval,
       super(const TrustedDevicesState());

  final TrustedDevicesClient _client;
  final ILoadWifiStatusUseCase? _loadWifiStatus;
  final IReadWifiProfileSecretUseCase? _readWifiProfileSecret;
  final Duration _pollInterval;

  Timer? _pollTimer;
  Timer? _bannerTimer;
  bool _started = false;
  bool _polling = false;
  bool _provisioningPolling = false;

  static const String _unavailable =
      'El motor de confianza no está disponible.';
  static const String _pairedNotice = 'Dispositivo vinculado.';
  static const String _waitingPeerNotice = 'Esperando al otro dispositivo…';
  static const String _provisioningRequestedNotice =
      'Pedido de aprovisionamiento enviado.';
  static const String _provisioningAppliedNotice =
      'Aprovisionamiento aplicado; el pareo quedó completo.';
  static const String _provisioningRejectedNotice =
      'El otro dispositivo rechazó el aprovisionamiento.';

  static const Set<TrustEventKind> _bannerKinds = <TrustEventKind>{
    TrustEventKind.pingReceived,
    TrustEventKind.pongReceived,
    TrustEventKind.paired,
    TrustEventKind.unpaired,
    TrustEventKind.error,
  };

  /// Carga inicial idempotente y arranque del sondeo periódico.
  ///
  /// Se puede volver a llamar para reintentar cuando el daemon no responde:
  /// el timer se crea una sola vez y el estado ocupado evita solapamientos.
  Future<void> load() async {
    if (isClosed || state.busy) {
      return;
    }
    if (!_started) {
      _started = true;
      _pollTimer = Timer.periodic(_pollInterval, (_) => unawaited(_poll()));
    }

    emit(state.copyWith(busy: true, error: null, notice: null));

    final health = await _client.health();
    if (isClosed) {
      return;
    }
    if (health.valueOrNull != true) {
      emit(
        state.copyWith(
          busy: false,
          daemonAvailable: false,
          loaded: true,
          error: _unavailable,
        ),
      );
      return;
    }

    await _reloadAll(silent: false);
  }

  void setTransport(TrustTransport transport) {
    if (isClosed) {
      return;
    }
    emit(state.copyWith(transport: transport, error: null, notice: null));
  }

  void setPeerAddress(String address) {
    if (isClosed) {
      return;
    }
    emit(state.copyWith(peerAddress: address, error: null, notice: null));
  }

  void setPeerPort(int port) {
    if (isClosed) {
      return;
    }
    emit(state.copyWith(peerPort: port, error: null, notice: null));
  }

  /// Carga los pares que ya conoce BlueZ; con [scan] hace un escaneo corto.
  Future<void> loadBluetoothPeers({bool scan = false}) async {
    if (isClosed || state.bluetoothPeersLoading) {
      return;
    }

    emit(
      state.copyWith(bluetoothPeersLoading: true, bluetoothPeersError: null),
    );

    final result = scan
        ? await _client.scanBluetoothPeers()
        : await _client.listBluetoothPeers();
    if (isClosed) {
      return;
    }

    final peers = result.valueOrNull;
    if (peers == null) {
      emit(
        state.copyWith(
          bluetoothPeersLoading: false,
          bluetoothPeersError: trustedDevicesErrorMessage(
            result.errorOrNull,
            fallback: 'No se pudo listar Bluetooth.',
          ),
        ),
      );
      return;
    }

    emit(
      state.copyWith(
        bluetoothPeers: peers,
        bluetoothPeersLoading: false,
        bluetoothPeersError: null,
      ),
    );
  }

  /// Elige un par Bluetooth y completa el formulario con su MAC.
  void selectBluetoothPeer(BtPeer peer) {
    if (isClosed) {
      return;
    }
    emit(
      state.copyWith(
        transport: TrustTransport.bluetooth,
        peerAddress: peer.address,
        error: null,
        notice: null,
      ),
    );
  }

  /// Pide WiFi y Bluetooth al peer y arranca la consulta automática.
  Future<void> completeDevice(TrustedDevice device) => requestProvisioning(
    device,
    kinds: const <ProvisioningKind>[
      ProvisioningKind.wifi,
      ProvisioningKind.bluetooth,
    ],
  );

  /// Pide los [kinds] indicados al dispositivo. El peer debe aprobarlo.
  Future<void> requestProvisioning(
    TrustedDevice device, {
    required List<ProvisioningKind> kinds,
    PairingTransport? transport,
  }) async {
    if (isClosed || state.busy || kinds.isEmpty) return;

    emit(
      state.copyWith(
        busy: true,
        error: null,
        notice: null,
        provisioningApply: null,
        provisioningPaused: false,
      ),
    );
    final result = await _client.requestProvisioning(
      deviceId: device.deviceId,
      kinds: kinds,
      transport: transport,
    );
    if (isClosed) return;

    final view = result.valueOrNull;
    if (view == null) {
      emit(
        state.copyWith(
          busy: false,
          error: trustedDevicesErrorMessage(
            result.errorOrNull,
            fallback: 'No se pudo pedir el aprovisionamiento.',
          ),
        ),
      );
      return;
    }
    emit(
      state.copyWith(
        busy: false,
        provisioningOutgoing: view,
        notice: _provisioningRequestedNotice,
        error: null,
      ),
    );
  }

  /// Aprueba un pedido entrante y envía los datos cifrados al solicitante.
  Future<bool> approveProvisioning(
    ProvisioningPendingView pending,
    TrustProvisioningData data,
  ) async {
    if (isClosed || state.busy) return false;

    emit(state.copyWith(busy: true, error: null, notice: null));
    final result = await _client.confirmProvisioning(
      provisioningId: pending.provisioningId,
      data: data,
    );
    if (isClosed) return false;

    if (result.valueOrNull == null) {
      emit(
        state.copyWith(
          busy: false,
          error: trustedDevicesErrorMessage(
            result.errorOrNull,
            fallback: 'No se pudo aprobar el aprovisionamiento.',
          ),
        ),
      );
      return false;
    }
    emit(
      state.copyWith(
        busy: false,
        provisioningPending: state.provisioningPending
            .where((item) => item.provisioningId != pending.provisioningId)
            .toList(growable: false),
        notice: 'Aprovisionamiento aprobado y enviado.',
        error: null,
      ),
    );
    return true;
  }

  /// Rechaza un pedido entrante sin compartir datos.
  Future<bool> rejectProvisioning(ProvisioningPendingView pending) async {
    if (isClosed || state.busy) return false;

    emit(state.copyWith(busy: true, error: null, notice: null));
    final result = await _client.rejectProvisioning(pending.provisioningId);
    if (isClosed) return false;

    if (result.valueOrNull == null) {
      emit(
        state.copyWith(
          busy: false,
          error: trustedDevicesErrorMessage(
            result.errorOrNull,
            fallback: 'No se pudo rechazar el aprovisionamiento.',
          ),
        ),
      );
      return false;
    }
    emit(
      state.copyWith(
        busy: false,
        provisioningPending: state.provisioningPending
            .where((item) => item.provisioningId != pending.provisioningId)
            .toList(growable: false),
        notice: 'Pedido de aprovisionamiento rechazado.',
        error: null,
      ),
    );
    return true;
  }

  /// Reintenta aplicar el resultado listo después de un fallo local.
  Future<void> retryProvisioning() async {
    if (isClosed || state.provisioningOutgoing == null) return;
    emit(state.copyWith(provisioningPaused: false, error: null, notice: null));
    await _pollProvisioning();
  }

  /// Lee los perfiles guardados para que el operador elija cuál compartir.
  Future<WifiStatus?> loadWifiProfiles() async {
    final useCase = _loadWifiStatus;
    if (useCase == null) return null;
    final output = await useCase.execute(const LoadWifiStatusInput());
    if (isClosed) return null;
    return switch (output) {
      LoadWifiStatusSuccess(:final status) => status,
      LoadWifiStatusFailed(:final error) => () {
        emit(
          state.copyWith(
            error: trustedDevicesErrorMessage(
              error,
              fallback: 'No se pudieron leer los perfiles WiFi.',
            ),
          ),
        );
        return null;
      }(),
    };
  }

  /// Lee la PSK de un perfil solo para cifrarla en la respuesta al peer.
  Future<WifiProfileSecret?> readWifiProfileSecret(
    String connectionName,
  ) async {
    final useCase = _readWifiProfileSecret;
    if (useCase == null) return null;
    final output = await useCase.execute(
      ReadWifiProfileSecretInput(connectionName: connectionName),
    );
    if (isClosed) return null;
    return switch (output) {
      ReadWifiProfileSecretSuccess(:final secret) => secret,
      ReadWifiProfileSecretFailed(:final error) => () {
        emit(
          state.copyWith(
            error: trustedDevicesErrorMessage(
              error,
              fallback: 'No se pudo leer la clave del perfil WiFi.',
            ),
          ),
        );
        return null;
      }(),
    };
  }

  void selectPending(String? id) {
    if (isClosed) {
      return;
    }
    emit(state.copyWith(selectedPendingId: id));
  }

  /// Inicia un pareo desde este equipo con el formulario actual.
  Future<void> startPairing() async {
    if (isClosed || state.busy) {
      return;
    }
    if (!state.formValid) {
      emit(
        state.copyWith(
          error: 'Indicá la dirección del otro dispositivo.',
          notice: null,
        ),
      );
      return;
    }

    final current = state;
    emit(current.copyWith(busy: true, error: null, notice: null));

    final transport = current.transport == TrustTransport.http
        ? PairingTransport.http
        : PairingTransport.bt;
    final result = await _client.start(
      transport: transport,
      host: current.peerAddress.trim(),
      port: current.transport == TrustTransport.http ? current.peerPort : null,
    );
    if (isClosed) {
      return;
    }

    final view = result.valueOrNull;
    if (view == null) {
      emit(
        state.copyWith(
          busy: false,
          error: trustedDevicesErrorMessage(
            result.errorOrNull,
            fallback: 'No se pudo iniciar el pareo.',
          ),
        ),
      );
      return;
    }

    await _applyView(view);
    if (isClosed) {
      return;
    }
    if (view.phase == PairingPhase.awaitingRemoteConfirm) {
      emit(state.copyWith(busy: false, notice: _waitingPeerNotice));
    } else {
      emit(state.copyWith(busy: false));
    }
  }

  /// Confirma localmente la sesión activa. Alias histórico del shell.
  Future<void> pair() => confirmPairing();

  Future<void> confirmPairing() async {
    if (isClosed || state.busy) {
      return;
    }
    final session = state.activeSession;
    if (session == null || session.phase != PairingPhase.awaitingLocalConfirm) {
      return;
    }

    emit(state.copyWith(busy: true, error: null, notice: null));

    final result = await _client.confirm(session.pairingId, sas: session.sas);
    if (isClosed) {
      return;
    }

    final view = result.valueOrNull;
    if (view == null) {
      emit(
        state.copyWith(
          busy: false,
          error: trustedDevicesErrorMessage(
            result.errorOrNull,
            fallback: 'No se pudo confirmar el pareo.',
          ),
        ),
      );
      return;
    }

    await _applyView(view);
    if (isClosed) {
      return;
    }
    emit(state.copyWith(busy: false));
  }

  /// Rechaza una solicitud recibida. Alias de [cancelPairing].
  Future<void> rejectPairing() => cancelPairing();

  Future<void> cancelPairing() async {
    if (isClosed || state.busy) {
      return;
    }
    final session = state.activeSession;
    if (session == null || session.phase.isTerminal) {
      return;
    }

    emit(state.copyWith(busy: true, error: null, notice: null));

    final result = session.role == PairingRole.responder
        ? await _client.reject(session.pairingId)
        : await _client.cancel(session.pairingId);
    if (isClosed) {
      return;
    }

    final view = result.valueOrNull;
    if (view != null) {
      await _applyView(view);
      if (isClosed) {
        return;
      }
    }

    final remaining = state.pending
        .where((item) => item.pairingId != session.pairingId)
        .toList(growable: false);
    var next = state.copyWith(
      busy: false,
      pairing: null,
      pending: remaining,
      selectedPendingId: _selectionAfter(remaining),
    );
    if (view == null) {
      next = next.copyWith(
        error: trustedDevicesErrorMessage(
          result.errorOrNull,
          fallback: 'No se pudo cancelar el pareo.',
        ),
        notice: null,
      );
    }
    emit(next);
  }

  /// Rechaza una solicitud entrante concreta.
  ///
  /// El modal global puede rechazar sin cambiar antes la selección del
  /// operador; por eso recibe la vista y no usa [state.activeSession].
  Future<void> rejectIncoming(PairingSessionView session) async {
    if (isClosed || state.busy || session.phase.isTerminal) {
      return;
    }

    emit(state.copyWith(busy: true, error: null, notice: null));

    final result = await _client.reject(session.pairingId);
    if (isClosed) {
      return;
    }

    final failed = result.errorOrNull != null;
    final remaining = failed
        ? state.pending
        : state.pending
              .where((item) => item.pairingId != session.pairingId)
              .toList(growable: false);
    final wasActive = state.pairing?.pairingId == session.pairingId;
    var next = state.copyWith(
      busy: false,
      pairing: failed || !wasActive ? state.pairing : null,
      pending: remaining,
      selectedPendingId: failed
          ? state.selectedPendingId
          : _selectionAfter(remaining),
      notice: failed ? null : 'Solicitud rechazada.',
    );
    if (failed) {
      next = next.copyWith(
        error: trustedDevicesErrorMessage(
          result.errorOrNull,
          fallback: 'No se pudo rechazar la solicitud.',
        ),
        notice: null,
      );
    }
    emit(next);
  }

  /// Desvincula un dispositivo y actualiza la lista local.
  Future<void> unpair(TrustedDevice device) async {
    if (isClosed || state.busy) {
      return;
    }

    emit(state.copyWith(busy: true, error: null, notice: null));

    final result = await _client.unpair(device.deviceId);
    if (isClosed) {
      return;
    }

    final receipt = result.valueOrNull;
    if (receipt == null) {
      emit(
        state.copyWith(
          busy: false,
          error: trustedDevicesErrorMessage(
            result.errorOrNull,
            fallback: 'No se pudo desvincular el dispositivo.',
          ),
        ),
      );
      return;
    }

    emit(
      state.copyWith(
        busy: false,
        devices: state.devices
            .where((item) => item.id != device.id)
            .toList(growable: false),
        error: null,
        notice: receipt.peerNotified
            ? 'Dispositivo desvinculado.'
            : 'Desvinculado localmente; el par no respondió.',
      ),
    );
  }

  /// Alias de compatibilidad con la sección anterior.
  Future<void> revoke(String id) async {
    for (final device in state.devices) {
      if (device.id == id) {
        await unpair(device);
        return;
      }
    }
  }

  /// Envía un ping al dispositivo y refresca su último contacto.
  Future<void> ping(TrustedDevice device, {PairingTransport? transport}) async {
    if (isClosed || state.busy || state.pingingDeviceId != null) {
      return;
    }

    emit(state.copyWith(pingingDeviceId: device.id, error: null, notice: null));

    final result = await _client.ping(
      device.deviceId,
      transport: transport ?? device.lastTransport,
    );
    if (isClosed) {
      return;
    }

    final receipt = result.valueOrNull;
    if (receipt == null) {
      // Los fallos de transporte llegan por el banner de eventos del engine;
      // no se copia el error crudo al DdAlert de la sección.
      final error = result.errorOrNull;
      final code = error?.code;
      final localError =
          code == 'trusted_device_not_found' ||
              code == 'trusted_endpoint_missing'
          ? trustedDevicesErrorMessage(
              error,
              fallback: 'El ping no obtuvo respuesta.',
            )
          : null;
      emit(state.copyWith(pingingDeviceId: null, error: localError));
      return;
    }

    emit(
      state.copyWith(
        pingingDeviceId: null,
        devices: <TrustedDevice>[
          for (final item in state.devices)
            if (item.id == device.id) receipt.device else item,
        ],
        error: null,
        notice: 'Pong en ${receipt.latency.inMilliseconds} ms.',
      ),
    );
  }

  void dismissBanner() {
    if (isClosed) {
      return;
    }
    _bannerTimer?.cancel();
    emit(state.copyWith(banner: null));
  }

  @override
  Future<void> close() {
    _pollTimer?.cancel();
    _bannerTimer?.cancel();
    return super.close();
  }

  Future<void> _poll() async {
    if (_polling || isClosed) {
      return;
    }
    _polling = true;
    try {
      if (!state.daemonAvailable) {
        final health = await _client.health();
        if (!isClosed && health.valueOrNull == true) {
          await _reloadAll(silent: true);
        }
        return;
      }

      await _refreshCollections();
      if (isClosed) {
        return;
      }

      final session = state.pairing;
      if (session != null &&
          session.role == PairingRole.initiator &&
          session.phase == PairingPhase.awaitingRemoteConfirm) {
        final result = await _client.refresh(session.pairingId);
        if (isClosed) {
          return;
        }
        final view = result.valueOrNull;
        if (view != null) {
          await _applyView(view);
          if (isClosed) {
            return;
          }
        }
      }

      await _pollEvents();
      await _pollProvisioning();
    } finally {
      _polling = false;
    }
  }

  Future<void> _pollProvisioning() async {
    if (_provisioningPolling || isClosed || state.provisioningPaused) return;
    final outgoing = state.provisioningOutgoing;
    if (outgoing == null) return;

    _provisioningPolling = true;
    try {
      final result = await _client.applyProvisioning(
        provisioningId: outgoing.provisioningId,
        deviceId: outgoing.deviceId,
      );
      if (isClosed) return;

      final view = result.valueOrNull;
      if (view == null) {
        final code = result.errorOrNull?.code;
        if (code == 'trust_provisioning_not_found' ||
            code == 'trust_provisioning_expired') {
          emit(
            state.copyWith(
              provisioningOutgoing: null,
              provisioningPaused: false,
              error: trustedDevicesErrorMessage(
                result.errorOrNull,
                fallback: 'El pedido de aprovisionamiento ya no está vigente.',
              ),
            ),
          );
        } else {
          // No se reintenta en loop: el operador ve el fallo y decide.
          emit(
            state.copyWith(
              provisioningPaused: true,
              error: trustedDevicesErrorMessage(
                result.errorOrNull,
                fallback: 'No se pudo aplicar el aprovisionamiento.',
              ),
            ),
          );
        }
        return;
      }

      switch (view.state) {
        case ProvisioningApplyState.pending:
          emit(
            state.copyWith(provisioningApply: view, provisioningPaused: false),
          );
        case ProvisioningApplyState.applied:
          final devices = await _client.listDevices();
          if (isClosed) return;
          emit(
            state.copyWith(
              provisioningOutgoing: null,
              provisioningApply: view,
              devices: devices.valueOrNull ?? state.devices,
              notice: _provisioningAppliedNotice,
              error: null,
            ),
          );
        case ProvisioningApplyState.rejected:
          emit(
            state.copyWith(
              provisioningOutgoing: null,
              provisioningApply: view,
              notice: _provisioningRejectedNotice,
              error: null,
            ),
          );
        case ProvisioningApplyState.expired:
          emit(
            state.copyWith(
              provisioningOutgoing: null,
              provisioningApply: view,
              error: 'El pedido de aprovisionamiento expiró.',
            ),
          );
      }
    } finally {
      _provisioningPolling = false;
    }
  }

  Future<void> _reloadAll({required bool silent}) async {
    var identity = state.identity;
    if (identity == null) {
      final result = await _client.identity();
      if (isClosed) {
        return;
      }
      final fetched = result.valueOrNull;
      if (fetched == null) {
        if (!silent) {
          emit(
            state.copyWith(
              busy: false,
              daemonAvailable: true,
              loaded: true,
              error: trustedDevicesErrorMessage(
                result.errorOrNull,
                fallback: _unavailable,
              ),
            ),
          );
          return;
        }
      } else {
        identity = fetched;
      }
    }

    final transportInfo = await _loadTransportInfo();
    if (isClosed) {
      return;
    }

    final devicesResult = await _client.listDevices();
    if (isClosed) {
      return;
    }
    final devices = devicesResult.valueOrNull;
    if (devices == null) {
      emit(
        state.copyWith(
          busy: false,
          daemonAvailable: false,
          loaded: true,
          error: silent
              ? null
              : trustedDevicesErrorMessage(
                  devicesResult.errorOrNull,
                  fallback: _unavailable,
                ),
        ),
      );
      return;
    }

    final pendingResult = await _client.pending();
    if (isClosed) {
      return;
    }
    final pending = pendingResult.valueOrNull;
    if (pending == null) {
      emit(
        state.copyWith(
          busy: false,
          daemonAvailable: false,
          loaded: true,
          error: silent
              ? null
              : trustedDevicesErrorMessage(
                  pendingResult.errorOrNull,
                  fallback: _unavailable,
                ),
        ),
      );
      return;
    }

    final eventsResult = await _client.events();
    if (isClosed) {
      return;
    }
    final incoming = eventsResult.valueOrNull ?? const <TrustEvent>[];
    final provisioningResult = await _client.pendingProvisionings();
    if (isClosed) {
      return;
    }

    emit(
      state.copyWith(
        identity: identity,
        transportInfo: transportInfo,
        devices: devices,
        pending: pending,
        selectedPendingId: _selectionFor(pending),
        provisioningPending:
            provisioningResult.valueOrNull ?? state.provisioningPending,
        events: _mergeEvents(state.events, incoming),
        eventCursor: _maxEventId(state.eventCursor, incoming),
        busy: false,
        daemonAvailable: true,
        loaded: true,
        error: null,
      ),
    );
  }

  /// Lee el transporte local una vez; si falla conserva el último conocido.
  Future<TrustTransportInfo?> _loadTransportInfo() async {
    final result = await _client.transportInfo();
    return result.valueOrNull ?? state.transportInfo;
  }

  Future<void> _refreshCollections() async {
    final devicesResult = await _client.listDevices();
    if (isClosed) {
      return;
    }
    final devices = devicesResult.valueOrNull;
    if (devices == null) {
      emit(state.copyWith(daemonAvailable: false));
      return;
    }

    final pendingResult = await _client.pending();
    if (isClosed) {
      return;
    }
    final pending = pendingResult.valueOrNull;
    if (pending == null) {
      emit(state.copyWith(daemonAvailable: false));
      return;
    }

    final transportInfo = await _loadTransportInfo();
    if (isClosed) {
      return;
    }
    final provisioningResult = await _client.pendingProvisionings();
    if (isClosed) {
      return;
    }

    emit(
      state.copyWith(
        transportInfo: transportInfo,
        devices: devices,
        pending: pending,
        selectedPendingId: _selectionFor(pending),
        provisioningPending:
            provisioningResult.valueOrNull ?? state.provisioningPending,
      ),
    );
  }

  Future<void> _pollEvents({bool announce = true}) async {
    final result = await _client.events(since: state.eventCursor);
    if (isClosed) {
      return;
    }
    final incoming = result.valueOrNull;
    if (incoming == null || incoming.isEmpty) {
      return;
    }

    TrustEvent? banner;
    if (announce) {
      final ordered = <TrustEvent>[...incoming]
        ..sort((left, right) => left.id.compareTo(right.id));
      for (final event in ordered) {
        if (_bannerKinds.contains(event.kind)) {
          banner = event;
        }
      }
    }

    var next = state.copyWith(
      events: _mergeEvents(state.events, incoming),
      eventCursor: _maxEventId(state.eventCursor, incoming),
    );
    if (banner != null) {
      next = next.copyWith(banner: banner);
      // El aviso de desvinculación solo se escribe si el evento más reciente
      // sigue siendo el `unpaired`; un banner posterior no se pisa.
      if (banner.kind == TrustEventKind.unpaired) {
        final name = banner.deviceName.trim();
        next = next.copyWith(
          notice: name.isEmpty
              ? 'Un dispositivo se desvinculó.'
              : '$name se desvinculó.',
        );
      }
    }
    emit(next);

    if (banner != null) {
      _armBannerTimer(banner);
    }
  }

  Future<void> _applyView(PairingSessionView view) async {
    if (isClosed) {
      return;
    }

    if (view.phase == PairingPhase.confirmed) {
      final result = await _client.listDevices();
      if (isClosed) {
        return;
      }
      emit(
        state.copyWith(
          devices: result.valueOrNull ?? state.devices,
          pairing: null,
          pending: const <PairingSessionView>[],
          selectedPendingId: null,
          notice: _pairedNotice,
          error: null,
        ),
      );
      return;
    }

    if (view.phase.isTerminal) {
      final remaining = state.pending
          .where((item) => item.pairingId != view.pairingId)
          .toList(growable: false);
      final message = _terminalMessage(view);
      emit(
        state.copyWith(
          pairing: null,
          pending: remaining,
          selectedPendingId: _selectionAfter(remaining),
          notice: view.lastError == null ? message : null,
          error:
              view.lastError ??
              (view.phase == PairingPhase.failed ? message : null),
        ),
      );
      return;
    }

    if (view.role == PairingRole.initiator) {
      emit(
        state.copyWith(
          pairing: view,
          notice: view.phase == PairingPhase.awaitingRemoteConfirm
              ? _waitingPeerNotice
              : null,
        ),
      );
      return;
    }

    final pending = <PairingSessionView>[...state.pending];
    final index = pending.indexWhere(
      (item) => item.pairingId == view.pairingId,
    );
    if (index >= 0) {
      pending[index] = view;
    } else {
      pending.add(view);
    }
    emit(
      state.copyWith(
        pending: pending,
        selectedPendingId: state.selectedPendingId ?? view.pairingId,
      ),
    );
  }

  String? _selectionFor(List<PairingSessionView> pending) {
    final current = state.selectedPendingId;
    if (current != null &&
        pending.any((session) => session.pairingId == current)) {
      return current;
    }
    return pending.isEmpty ? null : pending.first.pairingId;
  }

  String? _selectionAfter(List<PairingSessionView> pending) {
    if (pending.isEmpty) {
      return null;
    }
    final current = state.selectedPendingId;
    if (current != null &&
        pending.any((session) => session.pairingId == current)) {
      return current;
    }
    return pending.first.pairingId;
  }

  String _terminalMessage(PairingSessionView view) => switch (view.phase) {
    PairingPhase.rejected => 'Solicitud rechazada.',
    PairingPhase.cancelled => 'Pareo cancelado.',
    PairingPhase.expired => 'La solicitud de pareo expiró.',
    PairingPhase.failed => 'El pareo falló.',
    _ => 'Pareo finalizado.',
  };

  List<TrustEvent> _mergeEvents(
    List<TrustEvent> current,
    List<TrustEvent> incoming,
  ) {
    final byId = <int, TrustEvent>{
      for (final event in current) event.id: event,
      for (final event in incoming) event.id: event,
    };
    final sorted = byId.values.toList()
      ..sort((left, right) => right.id.compareTo(left.id));
    return sorted.take(20).toList(growable: false);
  }

  int? _maxEventId(int? current, List<TrustEvent> incoming) {
    var max = current;
    for (final event in incoming) {
      if (max == null || event.id > max) {
        max = event.id;
      }
    }
    return max;
  }

  /// Los errores quedan visibles hasta que el operador los cierre; el resto se
  /// oculta solo para no tapar la pantalla.
  void _armBannerTimer(TrustEvent event) {
    _bannerTimer?.cancel();
    if (event.kind == TrustEventKind.error) return;
    _bannerTimer = Timer(const Duration(seconds: 5), () {
      if (!isClosed) {
        emit(state.copyWith(banner: null));
      }
    });
  }
}
