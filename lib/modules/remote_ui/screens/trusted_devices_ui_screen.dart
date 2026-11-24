// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/remote_ui/entities/ui_event.dart';
import 'package:dry_devil/modules/remote_ui/entities/ui_node.dart';
import 'package:dry_devil/modules/remote_ui/entities/ui_screen.dart';
import 'package:dry_devil/modules/remote_ui/services/ui_screen_definition.dart';
import 'package:dry_devil/modules/trusted_devices/components/trusted_devices_section/trusted_devices_error_message.dart';
import 'package:dry_devil/modules/trusted_devices/domain/usecases/trusted_devices_client/trusted_devices_client.dart';
import 'package:dry_devil/modules/trusted_devices/entities/bt_peer.dart';
import 'package:dry_devil/modules/trusted_devices/entities/pairing_session.dart';
import 'package:dry_devil/modules/trusted_devices/entities/public_identity.dart';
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
import 'package:dry_devil/modules/wifi_client/entities/wifi_status.dart';

/// Estado del servidor para la pantalla SDUI de confianza.
final class TrustedDevicesUiState {
  PublicIdentity? identity;
  TrustTransportInfo? transportInfo;
  List<TrustedDevice> devices = const <TrustedDevice>[];
  List<PairingSessionView> pendingPairings = const <PairingSessionView>[];
  PairingSessionView? pairing;
  List<ProvisioningPendingView> provisioningPending =
      const <ProvisioningPendingView>[];
  ProvisioningRequestView? outgoing;
  ProvisioningApplyView? apply;
  WifiStatus? wifiStatus;
  List<BtPeer> bluetoothPeers = const <BtPeer>[];

  String transport = 'http';
  String host = '';
  int port = 8768;
  String? selectedDeviceId;
  String? selectedPairingId;
  String? selectedProvisioningId;
  String? selectedWifiProfile;
  String wifiSsid = '';
  String wifiPsk = '';
  String wifiSecurity = 'wpa-psk';
  bool wantWifi = true;
  bool wantBt = true;
  bool busy = false;
  String message = '';
  String? error;

  PairingSessionView? get activePairing {
    final local = pairing;
    if (local != null && !local.phase.isTerminal) return local;
    final selected = selectedPairing;
    if (selected != null) return selected;
    return pendingPairings.isEmpty ? null : pendingPairings.first;
  }

  PairingSessionView? get selectedPairing {
    final id = selectedPairingId;
    if (id == null) return null;
    for (final item in pendingPairings) {
      if (item.pairingId == id) return item;
    }
    return null;
  }

  TrustedDevice? get selectedDevice {
    final id = selectedDeviceId;
    if (id == null) return null;
    for (final device in devices) {
      if (device.deviceId == id) return device;
    }
    return null;
  }

  ProvisioningPendingView? get selectedProvisioning {
    final id = selectedProvisioningId;
    if (id == null) return null;
    for (final item in provisioningPending) {
      if (item.provisioningId == id) return item;
    }
    return null;
  }
}

/// Pantalla SDUI de pareo y aprovisionamiento WiFi/BT.
///
/// Usa el mismo [TrustedDevicesClient] que la UI local y la control API. No
/// implementa criptografía ni transporte: solo presenta las vistas del daemon.
final class TrustedDevicesUiScreen implements IUiScreenDefinition {
  TrustedDevicesUiScreen({
    required TrustedDevicesClient client,
    required ILoadWifiStatusUseCase loadStatus,
    required IReadWifiProfileSecretUseCase readProfileSecret,
  }) : _client = client,
       _loadStatus = loadStatus,
       _readProfileSecret = readProfileSecret;

  final TrustedDevicesClient _client;
  final ILoadWifiStatusUseCase _loadStatus;
  final IReadWifiProfileSecretUseCase _readProfileSecret;

  @override
  String get id => 'trusted_devices';

  @override
  String get title => 'Dispositivos de confianza';

  @override
  Object createState() => TrustedDevicesUiState();

  @override
  Future<void> initialize(Object rawState) async {
    if (rawState is! TrustedDevicesUiState) return;
    await _reload(rawState);
  }

  @override
  bool isBusy(Object rawState) =>
      rawState is TrustedDevicesUiState && rawState.busy;

  @override
  UiScreen build(Object rawState) {
    final state = rawState as TrustedDevicesUiState;
    final identity = state.identity;
    final info = state.transportInfo;
    final active = state.activePairing;
    final device = state.selectedDevice;
    final pendingProvisioning = state.selectedProvisioning;

    return UiScreen(
      id: id,
      title: title,
      revision: 0,
      root: UiNode(
        type: 'screen',
        children: [
          const UiNode(
            type: 'header',
            props: {
              'title': 'Dispositivos de confianza',
              'subtitle': 'Pareo y aprovisionamiento WiFi/Bluetooth',
            },
          ),
          if (state.error != null)
            _alert('trust.error', state.error!, severity: 'error'),
          if (state.message.isNotEmpty)
            _alert('trust.message', state.message, severity: 'info'),
          UiNode(
            type: 'section',
            props: {'title': 'Este dispositivo'},
            children: [
              if (identity != null) ...[
                _info('trust.identity.name', 'Nombre', identity.name),
                _info('trust.identity.guid', 'GUID', identity.deviceId),
                _info(
                  'trust.identity.fingerprint',
                  'Huella',
                  _shortFingerprint(identity.fingerprint),
                ),
              ],
              _info(
                'trust.bt.mac',
                'Mi MAC BT',
                info?.bluetoothAddress ?? 'No detectada',
              ),
              _info(
                'trust.bt.bridge',
                'Bridge BT',
                (info?.bluetoothBridge ?? false) ? 'Activo' : 'Inactivo',
              ),
              _info(
                'trust.identity.bt.state',
                'Estado BT',
                _bluetoothStateLabel(info),
              ),
              _info(
                'trust.http.port',
                'Puerto HTTP',
                '${info?.httpPort ?? 8768}',
              ),
              UiNode(
                type: 'actions',
                children: [
                  _button('trust.refresh', 'Actualizar', enabled: !state.busy),
                ],
              ),
            ],
          ),
          _pairingSection(state, active),
          _devicesSection(state, device),
          _outgoingSection(state),
          _pendingProvisioningSection(state, pendingProvisioning),
        ],
      ),
    );
  }

  UiNode _pairingSection(
    TrustedDevicesUiState state,
    PairingSessionView? active,
  ) {
    final isBt = state.transport == 'bt';
    return UiNode(
      type: 'section',
      props: {'title': 'Vincular dispositivo'},
      children: [
        _field(
          'trust.transport',
          'Transporte',
          state.transport,
          kind: 'enum',
          choices: const <Map<String, String>>[
            {'value': 'http', 'label': 'HTTP'},
            {'value': 'bt', 'label': 'Bluetooth'},
          ],
        ),
        _field(
          'trust.host',
          isBt ? 'MAC Bluetooth' : 'IP o host',
          state.host,
          hint: isBt ? 'AA:BB:CC:DD:EE:FF' : '192.168.1.10',
        ),
        if (!isBt) _field('trust.port', 'Puerto', state.port, kind: 'integer'),
        if (isBt) ...[
          _button('trust.bt.scan', 'Buscar Bluetooth', enabled: !state.busy),
          if (state.bluetoothPeers.isNotEmpty)
            _list('trust.bt.peers', <Map<String, Object?>>[
              for (final peer in state.bluetoothPeers)
                <String, Object?>{
                  'title': peer.name.trim().isEmpty ? peer.address : peer.name,
                  'subtitle': peer.address,
                  'value': peer.address,
                  'selected':
                      state.host.trim().toUpperCase() ==
                      peer.address.toUpperCase(),
                  'action': <String, Object?>{
                    'type': 'event',
                    'event': 'trust.bt.select',
                  },
                },
            ]),
        ],
        if (active == null)
          _button(
            'trust.pair.start',
            'Iniciar pareo',
            style: 'primary',
            enabled: !state.busy && state.host.trim().isNotEmpty,
          )
        else
          _pairingCard(state, active),
        if (state.pendingPairings.isNotEmpty) ...[
          const UiNode(type: 'text', props: {'text': 'Solicitudes recibidas'}),
          _pairingList(state),
        ],
      ],
    );
  }

  UiNode _pairingCard(TrustedDevicesUiState state, PairingSessionView session) {
    final canConfirm =
        !state.busy && session.phase == PairingPhase.awaitingLocalConfirm;
    final isResponder = session.role == PairingRole.responder;
    return UiNode(
      type: 'section',
      props: {'title': 'Pareo en curso'},
      children: [
        _info('trust.sas', 'Código SAS', _groupedSas(session.sas)),
        _info('trust.peer', 'Equipo', _peerLabel(session)),
        _info('trust.peer.guid', 'GUID del par', session.peerDeviceId),
        _info(
          'trust.transport.active',
          'Transporte',
          session.transport == PairingTransport.http ? 'HTTP' : 'Bluetooth',
        ),
        _info('trust.phase', 'Estado', _phaseLabel(session.phase)),
        if (session.lastError != null)
          _alert('trust.pair.error', session.lastError!, severity: 'error'),
        UiNode(
          type: 'actions',
          children: [
            if (canConfirm) ...[
              _button(
                'trust.pair.confirm',
                'Confirmar',
                style: 'primary',
                enabled: true,
              ),
              _button('trust.pair.reject', 'Rechazar', danger: true),
            ] else if (session.role == PairingRole.initiator &&
                session.phase == PairingPhase.awaitingRemoteConfirm) ...[
              _button('trust.pair.refresh', 'Consultar', enabled: !state.busy),
              _button('trust.pair.cancel', 'Cancelar', danger: true),
            ] else if (!isResponder &&
                session.phase != PairingPhase.confirmed &&
                !session.phase.isTerminal)
              _button('trust.pair.cancel', 'Cancelar', danger: true),
          ],
        ),
      ],
    );
  }

  UiNode _pairingList(TrustedDevicesUiState state) {
    return _list('trust.pairing.list', <Map<String, Object?>>[
      for (final item in state.pendingPairings)
        <String, Object?>{
          'title': _peerLabel(item),
          'subtitle': _phaseLabel(item.phase),
          'value': item.pairingId,
          'selected': state.activePairing?.pairingId == item.pairingId,
          'action': <String, Object?>{
            'type': 'event',
            'event': 'trust.pair.select',
          },
        },
    ]);
  }

  UiNode _devicesSection(TrustedDevicesUiState state, TrustedDevice? selected) {
    return UiNode(
      type: 'section',
      props: {'title': 'Dispositivos vinculados'},
      children: [
        if (state.devices.isEmpty)
          const UiNode(
            type: 'text',
            props: {'text': 'Todavía no hay dispositivos vinculados.'},
          )
        else
          _list('trust.devices', <Map<String, Object?>>[
            for (final device in state.devices)
              <String, Object?>{
                'title': device.label,
                'subtitle':
                    '${device.transport == TrustTransport.http ? 'HTTP' : 'Bluetooth'} · '
                    '${device.endpoints.length} destino(s)',
                'value': device.deviceId,
                'selected': state.selectedDeviceId == device.deviceId,
                'action': <String, Object?>{
                  'type': 'event',
                  'event': 'trust.device.select',
                },
              },
          ]),
        if (selected != null) ...[
          const UiNode(
            type: 'text',
            props: {'text': 'Dispositivo seleccionado'},
          ),
          _info('trust.device.guid', 'GUID', selected.deviceId),
          _info(
            'trust.device.fingerprint',
            'Huella',
            _shortFingerprint(selected.fingerprint),
          ),
          _info(
            'trust.device.endpoints',
            'Destinos',
            _endpointsLabel(selected),
          ),
          UiNode(
            type: 'actions',
            children: [
              _button(
                'trust.device.ping.http',
                'Ping HTTP',
                enabled: !state.busy,
              ),
              _button('trust.device.ping.bt', 'Ping BT', enabled: !state.busy),
              _button(
                'trust.device.complete',
                'Completar WiFi + BT',
                style: 'primary',
                enabled: !state.busy,
              ),
              _button(
                'trust.device.complete.wifi',
                'Pedir WiFi',
                enabled: !state.busy,
              ),
              _button(
                'trust.device.complete.bt',
                'Pedir BT',
                enabled: !state.busy,
              ),
              _button(
                'trust.device.unpair',
                'Desvincular',
                danger: true,
                enabled: !state.busy,
              ),
            ],
          ),
        ],
      ],
    );
  }

  UiNode _outgoingSection(TrustedDevicesUiState state) {
    final outgoing = state.outgoing;
    final apply = state.apply;
    if (outgoing == null && apply == null) {
      return const UiNode(type: 'section', props: {'title': ''}, children: []);
    }
    return UiNode(
      type: 'section',
      props: {'title': 'Aprovisionamiento saliente'},
      children: [
        if (outgoing != null) ...[
          _info('trust.outgoing.device', 'Equipo', outgoing.deviceName),
          _info(
            'trust.outgoing.kinds',
            'Servicios',
            _kindsLabel(outgoing.kinds),
          ),
          _info(
            'trust.outgoing.transport',
            'Transporte',
            outgoing.transport == PairingTransport.http ? 'HTTP' : 'Bluetooth',
          ),
        ],
        if (apply != null)
          _info('trust.outgoing.state', 'Estado', _applyLabel(apply)),
        if (outgoing != null)
          _button(
            'trust.outgoing.apply',
            'Consultar y aplicar',
            style: 'primary',
            enabled: !state.busy,
          ),
      ],
    );
  }

  UiNode _pendingProvisioningSection(
    TrustedDevicesUiState state,
    ProvisioningPendingView? pending,
  ) {
    if (pending == null) {
      return const UiNode(type: 'section', props: {'title': ''}, children: []);
    }
    final asksWifi = pending.kinds.contains(ProvisioningKind.wifi);
    final asksBt = pending.kinds.contains(ProvisioningKind.bluetooth);
    final info = state.transportInfo;
    final profiles = state.wifiStatus?.savedConnections ?? const <String>[];
    return UiNode(
      type: 'section',
      props: {'title': 'Pedido entrante'},
      children: [
        _info('trust.prov.peer', 'Equipo', pending.deviceName),
        _info('trust.prov.kinds', 'Servicios', _kindsLabel(pending.kinds)),
        _info(
          'trust.prov.transport',
          'Transporte',
          pending.transport == PairingTransport.http ? 'HTTP' : 'Bluetooth',
        ),
        _list('trust.prov.pending', <Map<String, Object?>>[
          for (final item in state.provisioningPending)
            <String, Object?>{
              'title': item.deviceName,
              'subtitle': _kindsLabel(item.kinds),
              'value': item.provisioningId,
              'selected': state.selectedProvisioningId == item.provisioningId,
              'action': <String, Object?>{
                'type': 'event',
                'event': 'trust.prov.select',
              },
            },
        ]),
        if (asksWifi) ...[
          UiNode(
            type: 'field',
            id: 'trust.prov.wifi',
            props: {
              'kind': 'bool',
              'label': 'Compartir WiFi',
              'value': state.wantWifi,
            },
            action: const UiAction(type: 'event', event: 'trust.prov.wifi'),
          ),
          if (state.wantWifi) ...[
            if (profiles.isEmpty)
              const UiNode(
                type: 'alert',
                props: {
                  'severity': 'warning',
                  'message': 'No hay perfiles guardados; aprobá WiFi desde la UI local.',
                },
              ),
            if (profiles.isNotEmpty) ...[
              const UiNode(type: 'text', props: {'text': 'Perfiles guardados'}),
              _list('trust.prov.profiles', <Map<String, Object?>>[
                for (final profile in profiles)
                  <String, Object?>{
                    'title': profile,
                    'subtitle': state.selectedWifiProfile == profile
                        ? 'Seleccionado'
                        : 'Tocar para leer SSID y clave',
                    'value': profile,
                    'selected': state.selectedWifiProfile == profile,
                    'action': <String, Object?>{
                      'type': 'event',
                      'event': 'trust.prov.profile',
                    },
                  },
              ]),
            ],
            _field(
              'trust.prov.ssid',
              'SSID',
              state.wifiSsid,
              hint: 'SSID de la red',
            ),
          ],
        ],
        if (asksBt) ...[
          UiNode(
            type: 'field',
            id: 'trust.prov.bt',
            props: {
              'kind': 'bool',
              'label': 'Compartir Bluetooth',
              'value': state.wantBt,
            },
            action: const UiAction(type: 'event', event: 'trust.prov.bt'),
          ),
          if (state.wantBt) ...[
            _info(
              'trust.prov.bt.mac',
              'Mi MAC BT',
              info?.bluetoothAddress ?? 'No detectada',
            ),
            _info(
              'trust.prov.bt.channel',
              'Canal',
              '${info?.bluetoothChannel ?? 2}',
            ),
            _info(
              'trust.prov.bt.bridge',
              'Puente',
              (info?.bluetoothBridge ?? false) ? 'Activo' : 'Inactivo',
            ),
            _info(
              'trust.prov.bt.state',
              'Estado BT',
              _bluetoothStateLabel(info),
            ),
          ],
        ],
        UiNode(
          type: 'actions',
          children: [
            _button(
              'trust.prov.approve',
              'Aprobar y enviar',
              style: 'primary',
              enabled: !state.busy,
            ),
            _button(
              'trust.prov.reject',
              'Rechazar',
              danger: true,
              enabled: !state.busy,
            ),
          ],
        ),
      ],
    );
  }

  @override
  Future<UiReduceResult> reduce(
    Object rawState,
    UiEvent event,
    UiScreenContext context,
  ) async {
    if (rawState is! TrustedDevicesUiState) {
      return UiReduceResult(
        state: rawState,
        error: const InvalidOperation('invalid_event'),
      );
    }
    final state = rawState;
    switch (event.event) {
      case 'trust.refresh':
        return _reload(state);
      case 'trust.transport':
        state.transport = event.value?.toString() == 'bt' ? 'bt' : 'http';
        return _result(state);
      case 'trust.host':
        state.host = event.value?.toString() ?? '';
        return _result(state);
      case 'trust.port':
        state.port = event.value is int
            ? event.value as int
            : int.tryParse(event.value?.toString() ?? '') ?? state.port;
        return _result(state);
      case 'trust.bt.scan':
        return _scanBluetooth(state);
      case 'trust.bt.select':
        state.host = event.value?.toString() ?? state.host;
        return _result(state);
      case 'trust.pair.start':
        return _startPairing(state);
      case 'trust.pair.confirm':
        return _pairAction(state, confirm: true);
      case 'trust.pair.reject':
        return _pairAction(state, reject: true);
      case 'trust.pair.cancel':
        return _pairAction(state, cancel: true);
      case 'trust.pair.refresh':
        return _pairAction(state, refresh: true);
      case 'trust.pair.select':
        state.selectedPairingId = event.value?.toString();
        return _result(state);
      case 'trust.device.select':
        state.selectedDeviceId = event.value?.toString();
        return _result(state);
      case 'trust.device.ping.http':
        return _ping(state, PairingTransport.http);
      case 'trust.device.ping.bt':
        return _ping(state, PairingTransport.bt);
      case 'trust.device.complete':
        return _requestProvisioning(state, const <ProvisioningKind>[
          ProvisioningKind.wifi,
          ProvisioningKind.bluetooth,
        ]);
      case 'trust.device.complete.wifi':
        return _requestProvisioning(state, const <ProvisioningKind>[
          ProvisioningKind.wifi,
        ]);
      case 'trust.device.complete.bt':
        return _requestProvisioning(state, const <ProvisioningKind>[
          ProvisioningKind.bluetooth,
        ]);
      case 'trust.device.unpair':
        return _unpair(state);
      case 'trust.outgoing.apply':
        return _applyOutgoing(state);
      case 'trust.prov.select':
        state.selectedProvisioningId = event.value?.toString();
        _selectProvisioningDefaults(state);
        return _result(state);
      case 'trust.prov.wifi':
        state.wantWifi = event.value == true;
        return _result(state);
      case 'trust.prov.bt':
        state.wantBt = event.value == true;
        return _result(state);
      case 'trust.prov.profile':
        return _selectProfile(state, event.value?.toString() ?? '');
      case 'trust.prov.ssid':
        final value = event.value?.toString() ?? '';
        if (value != state.wifiSsid) {
          state
            ..wifiPsk = ''
            ..wifiSecurity = 'wpa-psk'
            ..selectedWifiProfile = null;
        }
        state.wifiSsid = value;
        return _result(state);
      case 'trust.prov.approve':
        return _approve(state);
      case 'trust.prov.reject':
        return _reject(state);
    }
    return UiReduceResult(
      state: state,
      screen: build(state),
      error: const InvalidOperation('invalid_event'),
    );
  }

  Future<UiReduceResult> _reload(TrustedDevicesUiState state) async {
    state
      ..busy = true
      ..error = null
      ..message = '';
    try {
      final identity = await _client.identity();
      final devices = await _client.listDevices();
      final pairings = await _client.pending();
      final provisionings = await _client.pendingProvisionings();
      final transport = await _client.transportInfo();
      final wifi = await _loadStatus.execute(const LoadWifiStatusInput());

      state.identity = identity.valueOrNull;
      state.devices = devices.valueOrNull ?? state.devices;
      state.pendingPairings = pairings.valueOrNull ?? state.pendingPairings;
      state.provisioningPending =
          provisionings.valueOrNull ?? state.provisioningPending;
      state.transportInfo = transport.valueOrNull ?? state.transportInfo;
      if (wifi case LoadWifiStatusSuccess(:final status)) {
        state.wifiStatus = status;
        final candidate = status.ssid;
        if (candidate != null && status.savedConnections.contains(candidate)) {
          await _readSecret(state, candidate);
        }
      }
      final error = [
        identity.errorOrNull,
        devices.errorOrNull,
        pairings.errorOrNull,
        provisionings.errorOrNull,
      ].whereType<AppError>().firstOrNull;
      if (error != null) {
        state.error = trustedDevicesErrorMessage(
          error,
          fallback: 'No se pudo actualizar la confianza.',
        );
      }
      _selectProvisioningDefaults(state);
      if (state.selectedDeviceId == null && state.devices.isNotEmpty) {
        state.selectedDeviceId = state.devices.first.deviceId;
      }
    } finally {
      state.busy = false;
    }
    return _result(state);
  }

  Future<UiReduceResult> _scanBluetooth(TrustedDevicesUiState state) async {
    if (state.busy) return _result(state);
    state
      ..busy = true
      ..error = null;
    try {
      final result = await _client.scanBluetoothPeers();
      final peers = result.valueOrNull;
      if (peers == null) {
        return _fail(
          state,
          result.errorOrNull,
          'No se pudo buscar dispositivos Bluetooth.',
        );
      }
      state
        ..bluetoothPeers = peers
        ..message = peers.isEmpty
            ? 'No se encontraron dispositivos Bluetooth.'
            : '${peers.length} dispositivo(s) Bluetooth.';
      if (state.host.trim().isEmpty && peers.isNotEmpty) {
        state.host = peers.first.address;
      }
    } finally {
      state.busy = false;
    }
    return _result(state);
  }

  Future<UiReduceResult> _startPairing(TrustedDevicesUiState state) async {
    if (state.busy) return _result(state);
    final host = state.host.trim();
    if (host.isEmpty) {
      return _failText(state, 'Indicá la IP o la MAC del otro equipo.');
    }
    state
      ..busy = true
      ..error = null
      ..message = '';
    try {
      final result = await _client.start(
        transport: state.transport == 'bt'
            ? PairingTransport.bt
            : PairingTransport.http,
        host: host,
        port: state.transport == 'bt' ? null : state.port,
      );
      final view = result.valueOrNull;
      if (view == null) {
        return _fail(state, result.errorOrNull, 'No se pudo iniciar el pareo.');
      }
      state
        ..pairing = view
        ..message = view.phase == PairingPhase.awaitingRemoteConfirm
            ? 'Compará el SAS y esperá la confirmación del otro equipo.'
            : 'Pareo iniciado.';
      if (view.phase == PairingPhase.confirmed) {
        await _reloadCollections(state);
      }
    } finally {
      state.busy = false;
    }
    return _result(state);
  }

  Future<UiReduceResult> _pairAction(
    TrustedDevicesUiState state, {
    bool confirm = false,
    bool reject = false,
    bool cancel = false,
    bool refresh = false,
  }) async {
    final session = state.activePairing;
    if (session == null || state.busy) return _result(state);
    state
      ..busy = true
      ..error = null
      ..message = '';
    try {
      final result = confirm
          ? await _client.confirm(session.pairingId, sas: session.sas)
          : reject
          ? await _client.reject(session.pairingId)
          : cancel
          ? await _client.cancel(session.pairingId)
          : await _client.refresh(session.pairingId);
      final view = result.valueOrNull;
      if (view == null) {
        return _fail(
          state,
          result.errorOrNull,
          'No se pudo actualizar el pareo.',
        );
      }
      state.pairing = view.role == PairingRole.initiator ? view : null;
      state.selectedPairingId = view.role == PairingRole.responder
          ? view.pairingId
          : state.selectedPairingId;
      if (view.phase == PairingPhase.confirmed) {
        await _reloadCollections(state);
        state
          ..pairing = null
          ..message = 'Dispositivo vinculado.';
      } else if (view.phase.isTerminal) {
        state
          ..message = 'Pareo finalizado: ${_phaseLabel(view.phase)}.'
          ..pairing = null;
      } else {
        state.message = _phaseLabel(view.phase);
      }
    } finally {
      state.busy = false;
    }
    return _result(state);
  }

  Future<UiReduceResult> _ping(
    TrustedDevicesUiState state,
    PairingTransport transport,
  ) async {
    final device = state.selectedDevice;
    if (device == null || state.busy) return _result(state);
    state
      ..busy = true
      ..error = null
      ..message = '';
    try {
      final result = await _client.ping(device.deviceId, transport: transport);
      final receipt = result.valueOrNull;
      if (receipt == null) {
        return _fail(state, result.errorOrNull, 'El ping no obtuvo respuesta.');
      }
      state
        ..message = 'Pong en ${receipt.latency.inMilliseconds} ms.'
        ..devices = <TrustedDevice>[
          for (final item in state.devices)
            if (item.id == device.id) receipt.device else item,
        ];
    } finally {
      state.busy = false;
    }
    return _result(state);
  }

  Future<UiReduceResult> _requestProvisioning(
    TrustedDevicesUiState state,
    List<ProvisioningKind> kinds,
  ) async {
    final device = state.selectedDevice;
    if (device == null || state.busy) return _result(state);
    state
      ..busy = true
      ..error = null
      ..message = ''
      ..apply = null;
    try {
      final result = await _client.requestProvisioning(
        deviceId: device.deviceId,
        kinds: kinds,
      );
      final view = result.valueOrNull;
      if (view == null) {
        return _fail(
          state,
          result.errorOrNull,
          'No se pudo pedir el aprovisionamiento.',
        );
      }
      state
        ..outgoing = view
        ..message = 'Pedido enviado; el otro equipo debe aprobarlo.';
    } finally {
      state.busy = false;
    }
    return _result(state);
  }

  Future<UiReduceResult> _applyOutgoing(TrustedDevicesUiState state) async {
    final outgoing = state.outgoing;
    if (outgoing == null || state.busy) return _result(state);
    state
      ..busy = true
      ..error = null
      ..message = '';
    try {
      final result = await _client.applyProvisioning(
        provisioningId: outgoing.provisioningId,
        deviceId: outgoing.deviceId,
      );
      final view = result.valueOrNull;
      if (view == null) {
        return _fail(
          state,
          result.errorOrNull,
          'No se pudo consultar el aprovisionamiento.',
        );
      }
      state.apply = view;
      state.message = switch (view.state) {
        ProvisioningApplyState.pending =>
          'Esperando que el otro equipo apruebe…',
        ProvisioningApplyState.applied =>
          'Aprovisionamiento aplicado; el pareo quedó completo.',
        ProvisioningApplyState.rejected => 'El otro equipo rechazó el pedido.',
        ProvisioningApplyState.expired => 'El pedido expiró.',
      };
      if (view.state != ProvisioningApplyState.pending) {
        state.outgoing = null;
        if (view.state == ProvisioningApplyState.applied) {
          await _reloadCollections(state);
        }
      }
    } finally {
      state.busy = false;
    }
    return _result(state);
  }

  Future<UiReduceResult> _unpair(TrustedDevicesUiState state) async {
    final device = state.selectedDevice;
    if (device == null || state.busy) return _result(state);
    state
      ..busy = true
      ..error = null;
    try {
      final result = await _client.unpair(device.deviceId);
      final receipt = result.valueOrNull;
      if (receipt == null) {
        return _fail(
          state,
          result.errorOrNull,
          'No se pudo desvincular el dispositivo.',
        );
      }
      state
        ..devices = state.devices
            .where((item) => item.id != device.id)
            .toList(growable: false)
        ..selectedDeviceId = null
        ..message = receipt.peerNotified
            ? 'Dispositivo desvinculado.'
            : 'Desvinculado localmente; el par no respondió.';
    } finally {
      state.busy = false;
    }
    return _result(state);
  }

  Future<UiReduceResult> _approve(TrustedDevicesUiState state) async {
    final pending = state.selectedProvisioning;
    if (pending == null || state.busy) return _result(state);
    final data = _buildProvisioningData(state, pending);
    if (data == null) return _result(state);

    state
      ..busy = true
      ..error = null
      ..message = '';
    try {
      final result = await _client.confirmProvisioning(
        provisioningId: pending.provisioningId,
        data: data,
      );
      if (result.valueOrNull == null) {
        return _fail(
          state,
          result.errorOrNull,
          'No se pudo aprobar el aprovisionamiento.',
        );
      }
      state.provisioningPending = state.provisioningPending
          .where((item) => item.provisioningId != pending.provisioningId)
          .toList(growable: false);
      state
        ..selectedProvisioningId = state.provisioningPending.isEmpty
            ? null
            : state.provisioningPending.first.provisioningId
        ..message = 'Aprovisionamiento aprobado y enviado.';
      _selectProvisioningDefaults(state);
    } finally {
      state.busy = false;
    }
    return _result(state);
  }

  Future<UiReduceResult> _reject(TrustedDevicesUiState state) async {
    final pending = state.selectedProvisioning;
    if (pending == null || state.busy) return _result(state);
    state
      ..busy = true
      ..error = null;
    try {
      final result = await _client.rejectProvisioning(pending.provisioningId);
      if (result.valueOrNull == null) {
        return _fail(
          state,
          result.errorOrNull,
          'No se pudo rechazar el aprovisionamiento.',
        );
      }
      state.provisioningPending = state.provisioningPending
          .where((item) => item.provisioningId != pending.provisioningId)
          .toList(growable: false);
      state
        ..selectedProvisioningId = state.provisioningPending.isEmpty
            ? null
            : state.provisioningPending.first.provisioningId
        ..message = 'Pedido rechazado.';
      _selectProvisioningDefaults(state);
    } finally {
      state.busy = false;
    }
    return _result(state);
  }

  Future<UiReduceResult> _selectProfile(
    TrustedDevicesUiState state,
    String connectionName,
  ) async {
    if (connectionName.isEmpty) return _result(state);
    state.selectedWifiProfile = connectionName;
    await _readSecret(state, connectionName);
    return _result(state);
  }

  Future<void> _readSecret(
    TrustedDevicesUiState state,
    String connectionName,
  ) async {
    final output = await _readProfileSecret.execute(
      ReadWifiProfileSecretInput(connectionName: connectionName),
    );
    if (output case ReadWifiProfileSecretSuccess(:final secret)) {
      state
        ..wifiSsid = secret.ssid
        ..wifiPsk = secret.psk
        ..wifiSecurity = secret.security
        ..selectedWifiProfile = connectionName
        ..error = null;
    } else if (output case ReadWifiProfileSecretFailed(:final error)) {
      state.error = trustedDevicesErrorMessage(
        error,
        fallback:
            'No se pudo leer el perfil; elegí otro o aprobá desde la UI local.',
      );
    }
  }

  TrustProvisioningData? _buildProvisioningData(
    TrustedDevicesUiState state,
    ProvisioningPendingView pending,
  ) {
    TrustProvisioningWifi? wifi;
    if (pending.kinds.contains(ProvisioningKind.wifi) && state.wantWifi) {
      final ssid = state.wifiSsid.trim();
      if (ssid.isEmpty) {
        state.error = 'Elegí un perfil WiFi guardado.';
        return null;
      }
      if (state.selectedWifiProfile == null && state.wifiPsk.isEmpty) {
        state.error =
            'Elegí un perfil guardado; si no hay, aprobá desde la UI local.';
        return null;
      }
      wifi = TrustProvisioningWifi(
        ssid: ssid,
        security: state.wifiPsk.isEmpty
            ? 'open'
            : (state.wifiSecurity.isEmpty ? 'wpa-psk' : state.wifiSecurity),
        psk: state.wifiPsk,
      );
    }

    TrustProvisioningBluetooth? bluetooth;
    if (pending.kinds.contains(ProvisioningKind.bluetooth) && state.wantBt) {
      final info = state.transportInfo;
      final mac = info?.bluetoothAddress;
      if (mac == null || mac.isEmpty) {
        state.error = 'Bluetooth local no detectado; no se puede compartir esa configuración.';
        return null;
      }
      bluetooth = TrustProvisioningBluetooth(
        mac: mac,
        channel:
            info?.bluetoothChannel ??
            TrustTransportInfo.defaultBluetoothChannel,
        bridge: info?.bluetoothBridge ?? false,
      );
    }

    if (wifi == null && bluetooth == null) {
      state.error = 'Elegí al menos un servicio para compartir.';
      return null;
    }
    return TrustProvisioningData(wifi: wifi, bluetooth: bluetooth);
  }

  void _selectProvisioningDefaults(TrustedDevicesUiState state) {
    final pending =
        state.selectedProvisioning ??
        (state.provisioningPending.isEmpty
            ? null
            : state.provisioningPending.first);
    if (pending == null) return;
    state.selectedProvisioningId = pending.provisioningId;
    state.wantWifi = pending.kinds.contains(ProvisioningKind.wifi);
    state.wantBt = pending.kinds.contains(ProvisioningKind.bluetooth);
  }

  Future<void> _reloadCollections(TrustedDevicesUiState state) async {
    final devices = await _client.listDevices();
    final pairings = await _client.pending();
    final provisionings = await _client.pendingProvisionings();
    state.devices = devices.valueOrNull ?? state.devices;
    state.pendingPairings = pairings.valueOrNull ?? state.pendingPairings;
    state.provisioningPending =
        provisionings.valueOrNull ?? state.provisioningPending;
    if (state.selectedDeviceId == null && state.devices.isNotEmpty) {
      state.selectedDeviceId = state.devices.first.deviceId;
    }
    _selectProvisioningDefaults(state);
  }

  UiReduceResult _result(TrustedDevicesUiState state) =>
      UiReduceResult(state: state, screen: build(state));

  UiReduceResult _fail(
    TrustedDevicesUiState state,
    AppError? error,
    String fallback,
  ) {
    state.error = trustedDevicesErrorMessage(error, fallback: fallback);
    return UiReduceResult(
      state: state,
      screen: build(state),
      error: error ?? InvalidOperation(fallback),
    );
  }

  UiReduceResult _failText(TrustedDevicesUiState state, String message) {
    state.error = message;
    return UiReduceResult(
      state: state,
      screen: build(state),
      error: InvalidOperation(message),
    );
  }

  UiNode _list(String id, List<Map<String, Object?>> items) =>
      UiNode(id: id, type: 'list', props: {'items': items});

  UiNode _field(
    String id,
    String label,
    Object value, {
    String? hint,
    String kind = 'text',
    List<Map<String, String>>? choices,
  }) => UiNode(
    id: id,
    type: 'field',
    props: {
      'kind': kind,
      'label': label,
      'value': value,
      'hint': ?hint,
      'choices': ?choices,
    },
    action: UiAction(type: 'event', event: id),
  );

  UiNode _info(String id, String label, String value) =>
      UiNode(id: id, type: 'info', props: {'label': label, 'value': value});

  UiNode _alert(String id, String message, {String severity = 'error'}) =>
      UiNode(
        id: id,
        type: 'alert',
        props: {'severity': severity, 'message': message},
      );

  UiNode _button(
    String id,
    String label, {
    String style = 'secondary',
    bool enabled = true,
    bool danger = false,
  }) => UiNode(
    id: id,
    type: 'button',
    props: {
      'label': label,
      'style': danger ? 'danger' : style,
      'enabled': enabled,
    },
    action: UiAction(type: 'event', event: id),
  );

  static String _kindsLabel(List<ProvisioningKind> kinds) => kinds
      .map((kind) => kind == ProvisioningKind.wifi ? 'WiFi' : 'Bluetooth')
      .join(' + ');

  static String _phaseLabel(PairingPhase phase) => switch (phase) {
    PairingPhase.requested => 'Esperando datos',
    PairingPhase.awaitingLocalConfirm => 'Esperando confirmación local',
    PairingPhase.awaitingRemoteConfirm => 'Esperando al par',
    PairingPhase.confirmed => 'Confirmado',
    PairingPhase.rejected => 'Rechazado',
    PairingPhase.cancelled => 'Cancelado',
    PairingPhase.expired => 'Expirado',
    PairingPhase.failed => 'Error',
  };

  static String _applyLabel(ProvisioningApplyView view) => switch (view.state) {
    ProvisioningApplyState.pending => 'Pendiente',
    ProvisioningApplyState.applied => 'Aplicado',
    ProvisioningApplyState.rejected => 'Rechazado',
    ProvisioningApplyState.expired => 'Expirado',
  };

  static String _groupedSas(String sas) =>
      sas.length == 6 ? '${sas.substring(0, 3)} ${sas.substring(3)}' : sas;

  /// Nombre del peer con su rol corto, sin agregar filas nuevas.
  static String _peerLabel(PairingSessionView session) {
    final role = session.peerRole == TrustedDeviceRole.client
        ? 'Cliente'
        : 'Dry Devil';
    return '${session.peerName} · $role';
  }

  static String _shortFingerprint(String fingerprint) =>
      fingerprint.length <= 20
      ? fingerprint
      : '${fingerprint.substring(0, 16)}…'
            '${fingerprint.substring(fingerprint.length - 4)}';

  static String _endpointsLabel(TrustedDevice device) {
    if (device.endpoints.isEmpty) {
      return device.address == null
          ? '—'
          : '${device.address}:${device.port ?? '—'}';
    }
    return device.endpoints
        .map(
          (endpoint) => endpoint.transport == PairingTransport.http
              ? 'HTTP ${endpoint.host}:${endpoint.port}'
              : 'BT ${endpoint.host}',
        )
        .join(' · ');
  }

  static String _bluetoothStateLabel(TrustTransportInfo? info) {
    if (info == null) return 'Sin datos';
    if (info.bluetoothBlocked) return 'Bloqueado (rfkill)';
    if (!info.bluetoothPowered) return 'Apagado';
    if (!info.bluetoothConnectable) return 'Sin page scan';
    if (!info.bluetoothBridge) return 'Puente inactivo';
    return 'Listo';
  }
}
