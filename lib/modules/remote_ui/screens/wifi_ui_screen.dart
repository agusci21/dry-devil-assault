// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/remote_ui/entities/ui_event.dart';
import 'package:dry_devil/modules/remote_ui/entities/ui_node.dart';
import 'package:dry_devil/modules/remote_ui/entities/ui_screen.dart';
import 'package:dry_devil/modules/remote_ui/services/ui_screen_definition.dart';
import 'package:dry_devil/modules/wifi_client/entities/wifi_error_codes.dart';
import 'package:dry_devil/modules/wifi_client/domain/usecases/connect_wifi_network/i_connect_wifi_network_use_case.dart';
import 'package:dry_devil/modules/wifi_client/domain/usecases/connect_wifi_network/input_output/connect_wifi_network/connect_wifi_network_input.dart';
import 'package:dry_devil/modules/wifi_client/domain/usecases/connect_wifi_network/input_output/connect_wifi_network/connect_wifi_network_output.dart';
import 'package:dry_devil/modules/wifi_client/domain/usecases/disconnect_wifi/i_disconnect_wifi_use_case.dart';
import 'package:dry_devil/modules/wifi_client/domain/usecases/disconnect_wifi/input_output/disconnect_wifi/disconnect_wifi_input.dart';
import 'package:dry_devil/modules/wifi_client/domain/usecases/disconnect_wifi/input_output/disconnect_wifi/disconnect_wifi_output.dart';
import 'package:dry_devil/modules/wifi_client/domain/usecases/forget_wifi_network/i_forget_wifi_network_use_case.dart';
import 'package:dry_devil/modules/wifi_client/domain/usecases/forget_wifi_network/input_output/forget_wifi_network/forget_wifi_network_input.dart';
import 'package:dry_devil/modules/wifi_client/domain/usecases/forget_wifi_network/input_output/forget_wifi_network/forget_wifi_network_output.dart';
import 'package:dry_devil/modules/wifi_client/domain/usecases/load_wifi_status/i_load_wifi_status_use_case.dart';
import 'package:dry_devil/modules/wifi_client/domain/usecases/load_wifi_status/input_output/load_wifi_status/load_wifi_status_input.dart';
import 'package:dry_devil/modules/wifi_client/domain/usecases/load_wifi_status/input_output/load_wifi_status/load_wifi_status_output.dart';
import 'package:dry_devil/modules/wifi_client/domain/usecases/scan_wifi_networks/i_scan_wifi_networks_use_case.dart';
import 'package:dry_devil/modules/wifi_client/domain/usecases/scan_wifi_networks/input_output/scan_wifi_networks/scan_wifi_networks_input.dart';
import 'package:dry_devil/modules/wifi_client/domain/usecases/scan_wifi_networks/input_output/scan_wifi_networks/scan_wifi_networks_output.dart';
import 'package:dry_devil/modules/wifi_client/entities/wifi_network.dart';
import 'package:dry_devil/modules/wifi_client/entities/wifi_status.dart';

/// Mutable server-side state of the remote WiFi screen.
///
/// Only presentation state lives here: scans, reads and mutations go through
/// the WiFi use cases, so the daemon builds the same screen without Flutter.
final class WifiUiState {
  List<WifiNetwork> networks = const <WifiNetwork>[];
  WifiStatus? status;

  /// SSID of the network the operator picked. `null` when none is selected.
  String? selectedSsid;

  /// Passphrase typed for the selected network. Kept server-side only: the
  /// screen never echoes it back to the client.
  String password = '';

  bool busy = false;

  /// Last successful outcome (`Conectado`, `Perfil olvidado`, …).
  String message = '';

  /// Last failure, already mapped to a short message.
  String? error;
}

/// Remote WiFi screen: joins a network as a client and manages the profiles
/// NetworkManager keeps for this device.
final class WifiUiScreen implements IUiScreenDefinition {
  WifiUiScreen({
    required IScanWifiNetworksUseCase scanNetworks,
    required ILoadWifiStatusUseCase loadStatus,
    required IConnectWifiNetworkUseCase connect,
    required IDisconnectWifiUseCase disconnect,
    required IForgetWifiNetworkUseCase forget,
  }) : _scanNetworks = scanNetworks,
       _loadStatus = loadStatus,
       _connect = connect,
       _disconnect = disconnect,
       _forget = forget;

  final IScanWifiNetworksUseCase _scanNetworks;
  final ILoadWifiStatusUseCase _loadStatus;
  final IConnectWifiNetworkUseCase _connect;
  final IDisconnectWifiUseCase _disconnect;
  final IForgetWifiNetworkUseCase _forget;

  @override
  String get id => 'wifi';

  @override
  String get title => 'Redes WiFi';

  @override
  Object createState() => WifiUiState();

  @override
  Future<void> initialize(Object rawState) async {
    if (rawState is! WifiUiState) return;
    final state = rawState;
    await _loadStatusFromNetwork(state);
    // Best effort: a failing scan only leaves a message on the status card.
    await _loadNetworks(state);
  }

  @override
  bool isBusy(Object rawState) => rawState is WifiUiState && rawState.busy;

  @override
  UiScreen build(Object rawState) {
    final state = rawState as WifiUiState;
    final status = state.status;
    final selected = _networkBySsid(state, state.selectedSsid);
    final error = state.error;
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
              'title': 'Redes WiFi',
              'subtitle': 'Conectar el equipo a una red',
            },
          ),
          UiNode(
            type: 'section',
            props: {'title': 'Conexión'},
            children: [
              _info(
                'wifi.status',
                'SSID',
                status != null && status.connected
                    ? (status.ssid ?? 'Sin conexión')
                    : 'Sin conexión',
              ),
              _info('wifi.interface', 'Interfaz', status?.interfaceName ?? '—'),
              _info('wifi.ip', 'IP', status?.ipAddress ?? '—'),
              if (error != null) _alert('wifi.error', error, severity: 'error'),
              if (state.message.isNotEmpty)
                _alert('wifi.message', state.message, severity: 'info'),
              UiNode(
                type: 'actions',
                children: [
                  _button('wifi.scan', 'Buscar redes', enabled: !state.busy),
                  if (status != null && status.connected)
                    _button(
                      'wifi.disconnect',
                      'Desconectar',
                      enabled: !state.busy,
                    ),
                  const UiNode(
                    id: 'nav.home',
                    type: 'button',
                    props: {'label': 'Volver al inicio', 'style': 'secondary'},
                    action: UiAction.navigate('home'),
                  ),
                ],
              ),
            ],
          ),
          UiNode(
            type: 'section',
            props: {'title': 'Redes disponibles'},
            children: [
              if (state.networks.isEmpty)
                const UiNode(
                  id: 'wifi.networks.empty',
                  type: 'text',
                  props: {'text': 'Sin redes. Pulsá Buscar redes.'},
                )
              else
                _list('wifi.networks', _networkItems(state)),
              if (state.selectedSsid != null) ...[
                if (selected != null && !selected.isOpen) _passwordField(),
                _button(
                  'wifi.connect',
                  'Conectar',
                  style: 'primary',
                  enabled:
                      !state.busy &&
                      selected != null &&
                      (!selected.needsPassphrase || state.password.isNotEmpty),
                ),
              ],
            ],
          ),
          UiNode(
            type: 'section',
            props: {'title': 'Perfiles guardados'},
            children: [
              if (status == null || status.savedConnections.isEmpty)
                const UiNode(
                  id: 'wifi.profiles.empty',
                  type: 'text',
                  props: {'text': 'Sin perfiles guardados.'},
                )
              else
                _list('wifi.profiles', _profileItems(status)),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Future<UiReduceResult> reduce(
    Object rawState,
    UiEvent event,
    UiScreenContext context,
  ) async {
    if (rawState is! WifiUiState) {
      return UiReduceResult(
        state: rawState,
        error: const InvalidOperation('invalid_event'),
      );
    }
    final state = rawState;

    switch (event.event) {
      case 'wifi.scan':
        return _runScan(state);

      case 'wifi.select':
        return _select(state, event.value);

      case 'wifi.password':
        state.password = event.value?.toString() ?? '';
        return _result(state);

      case 'wifi.connect':
        return _runConnect(state);

      case 'wifi.disconnect':
        return _runDisconnect(state);

      case 'wifi.forget':
        return _runForget(state, event.value);
    }
    return _invalid(state);
  }

  // ---------------------------------------------------------------------
  // Events
  // ---------------------------------------------------------------------

  UiReduceResult _select(WifiUiState state, Object? rawValue) {
    final ssid = rawValue?.toString() ?? '';
    if (!state.networks.any((network) => network.ssid == ssid)) {
      return _invalid(state);
    }
    state
      ..selectedSsid = ssid
      ..password = '';
    return _result(state);
  }

  Future<UiReduceResult> _runScan(WifiUiState state) async {
    if (state.busy) return _result(state);
    state
      ..busy = true
      ..message = ''
      ..error = null;
    try {
      await _loadNetworks(state);
      await _loadStatusFromNetwork(state);
      if (state.error == null) state.message = 'Redes actualizadas.';
    } finally {
      state.busy = false;
    }
    return _result(state);
  }

  Future<UiReduceResult> _runConnect(WifiUiState state) async {
    if (state.busy) return _result(state);
    final selected = _networkBySsid(state, state.selectedSsid);
    if (selected == null) {
      state.error = 'Elegí una red de la lista.';
      return UiReduceResult(
        state: state,
        screen: build(state),
        error: const InvalidOperation('wifi_selection_missing'),
      );
    }
    if (selected.needsPassphrase && state.password.isEmpty) {
      state.error = 'Ingresá la clave de la red.';
      return UiReduceResult(
        state: state,
        screen: build(state),
        error: const InvalidOperation('wifi_password_required'),
      );
    }
    final password = state.password.isEmpty ? null : state.password;
    state
      ..busy = true
      ..message = ''
      ..error = null;
    try {
      final output = await _connect.execute(
        ConnectWifiNetworkInput(ssid: selected.ssid, password: password),
      );
      switch (output) {
        case ConnectWifiNetworkSuccess():
          state.message = 'Conexión solicitada.';
          await _loadStatusFromNetwork(state);
        case ConnectWifiNetworkFailed(:final error):
          state.error = error.code == WifiErrorCodes.secretsRequired
              ? 'NetworkManager no pudo usar la clave guardada. '
                    'Escribí la contraseña y reintentá.'
              : error.message;
      }
    } catch (error) {
      state.error = UnexpectedError('$error').message;
    } finally {
      state
        ..busy = false
        ..password = '';
    }
    return _result(state);
  }

  Future<UiReduceResult> _runDisconnect(WifiUiState state) async {
    if (state.busy) return _result(state);
    state
      ..busy = true
      ..message = ''
      ..error = null;
    try {
      final output = await _disconnect.execute(const DisconnectWifiInput());
      switch (output) {
        case DisconnectWifiSuccess():
          state.message = 'Desconexión solicitada.';
          await _loadStatusFromNetwork(state);
        case DisconnectWifiFailed(:final error):
          state.error = error.message;
      }
    } catch (error) {
      state.error = UnexpectedError('$error').message;
    } finally {
      state.busy = false;
    }
    return _result(state);
  }

  Future<UiReduceResult> _runForget(WifiUiState state, Object? rawValue) async {
    if (state.busy) return _result(state);
    final name = rawValue?.toString() ?? '';
    final saved = state.status?.savedConnections ?? const <String>[];
    if (name.isEmpty || !saved.contains(name)) {
      state.error = 'El perfil ya no existe.';
      return UiReduceResult(
        state: state,
        screen: build(state),
        error: const InvalidOperation('wifi_profile_missing'),
      );
    }
    state
      ..busy = true
      ..message = ''
      ..error = null;
    try {
      final output = await _forget.execute(
        ForgetWifiNetworkInput(connectionName: name),
      );
      switch (output) {
        case ForgetWifiNetworkSuccess():
          state.message = 'Perfil olvidado.';
          await _loadStatusFromNetwork(state);
        case ForgetWifiNetworkFailed(:final error):
          state.error = error.message;
      }
    } catch (error) {
      state.error = UnexpectedError('$error').message;
    } finally {
      state.busy = false;
    }
    return _result(state);
  }

  // ---------------------------------------------------------------------
  // Loaders
  // ---------------------------------------------------------------------

  Future<void> _loadStatusFromNetwork(WifiUiState state) async {
    try {
      final output = await _loadStatus.execute(const LoadWifiStatusInput());
      switch (output) {
        case LoadWifiStatusSuccess(:final status):
          state.status = status;
          _pruneSelection(state);
        case LoadWifiStatusFailed(:final error):
          state.error = error.message;
      }
    } catch (error) {
      state.error = UnexpectedError('$error').message;
    }
  }

  Future<void> _loadNetworks(WifiUiState state) async {
    try {
      final output = await _scanNetworks.execute(const ScanWifiNetworksInput());
      switch (output) {
        case ScanWifiNetworksSuccess(:final networks):
          state.networks = networks;
          _pruneSelection(state);
        case ScanWifiNetworksFailed(:final error):
          state.error = error.message;
      }
    } catch (error) {
      state.error = UnexpectedError('$error').message;
    }
  }

  // ---------------------------------------------------------------------
  // Builders
  // ---------------------------------------------------------------------

  List<Map<String, Object?>> _networkItems(WifiUiState state) {
    return [
      for (final network in state.networks)
        {
          'title': _ssidLabel(network.ssid),
          'subtitle':
              '${network.signal}% · '
              '${network.isOpen ? 'abierta' : network.security}',
          'value': network.ssid,
          'selected': state.selectedSsid == network.ssid,
          'action': {'type': 'event', 'event': 'wifi.select'},
        },
    ];
  }

  List<Map<String, Object?>> _profileItems(WifiStatus status) {
    return [
      for (final name in status.savedConnections)
        {
          'title': name,
          'subtitle': 'Guardada por NetworkManager',
          'value': name,
          'selected': false,
          'action': {'type': 'event', 'event': 'wifi.forget'},
        },
    ];
  }

  UiNode _list(String id, List<Map<String, Object?>> items) {
    return UiNode(id: id, type: 'list', props: {'items': items});
  }

  UiNode _passwordField() {
    return const UiNode(
      id: 'wifi.password',
      type: 'field',
      props: {
        'kind': 'text',
        'label': 'Clave',
        'value': '',
        'hint': 'Clave de la red; NetworkManager puede guardarla',
      },
      action: UiAction(type: 'event', event: 'wifi.password'),
    );
  }

  UiNode _info(String id, String label, String value) {
    return UiNode(
      id: id,
      type: 'info',
      props: {'label': label, 'value': value},
    );
  }

  UiNode _alert(String id, String message, {String severity = 'error'}) {
    return UiNode(
      id: id,
      type: 'alert',
      props: {'severity': severity, 'message': message},
    );
  }

  UiNode _button(
    String id,
    String label, {
    String style = 'secondary',
    bool enabled = true,
  }) {
    return UiNode(
      id: id,
      type: 'button',
      props: {'label': label, 'style': style, 'enabled': enabled},
      action: UiAction(type: 'event', event: id),
    );
  }

  // ---------------------------------------------------------------------
  // Helpers
  // ---------------------------------------------------------------------

  WifiNetwork? _networkBySsid(WifiUiState state, String? ssid) {
    if (ssid == null || ssid.isEmpty) return null;
    for (final network in state.networks) {
      if (network.ssid == ssid) return network;
    }
    return null;
  }

  /// Drops a selection whose SSID vanished from the last scan.
  void _pruneSelection(WifiUiState state) {
    final selected = state.selectedSsid;
    if (selected == null) return;
    if (_networkBySsid(state, selected) == null) {
      state
        ..selectedSsid = null
        ..password = '';
    }
  }

  /// Hidden networks report an empty SSID and cannot be joined from this
  /// screen, which has no free-text SSID field.
  String _ssidLabel(String ssid) => ssid.isEmpty ? 'Red oculta' : ssid;

  UiReduceResult _result(WifiUiState state) {
    return UiReduceResult(state: state, screen: build(state));
  }

  UiReduceResult _invalid(WifiUiState state) {
    return UiReduceResult(
      state: state,
      screen: build(state),
      error: const InvalidOperation('invalid_event'),
    );
  }
}
