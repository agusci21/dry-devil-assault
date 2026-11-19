import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/wifi_client/components/wifi_client_panel/cubit/wifi_client_state.dart';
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

/// Presentation state of the WiFi client panel.
///
/// Every read and mutation goes through the injected use cases; the cubit only
/// guards concurrent operations and maps `Success`/`Failed` to the state.
final class WifiClientCubit extends Cubit<WifiClientState> {
  WifiClientCubit({
    required IScanWifiNetworksUseCase scanNetworks,
    required ILoadWifiStatusUseCase loadStatus,
    required IConnectWifiNetworkUseCase connectNetwork,
    required IDisconnectWifiUseCase disconnectWifi,
    required IForgetWifiNetworkUseCase forgetNetwork,
  }) : _scanNetworks = scanNetworks,
       _loadStatus = loadStatus,
       _connectNetwork = connectNetwork,
       _disconnectWifi = disconnectWifi,
       _forgetNetwork = forgetNetwork,
       super(const WifiClientState());

  final IScanWifiNetworksUseCase _scanNetworks;
  final ILoadWifiStatusUseCase _loadStatus;
  final IConnectWifiNetworkUseCase _connectNetwork;
  final IDisconnectWifiUseCase _disconnectWifi;
  final IForgetWifiNetworkUseCase _forgetNetwork;

  /// First read when the panel opens: scan and status.
  Future<void> initialize() => refresh();

  /// Re-reads the visible networks and the current connection.
  Future<void> refresh() async {
    if (state.isLoading || state.isBusy) return;
    emit(state.copyWith(isLoading: true, error: null));
    try {
      final scan = await _scanNetworks.execute(const ScanWifiNetworksInput());
      final status = await _loadStatus.execute(const LoadWifiStatusInput());

      List<WifiNetwork> networks = state.networks;
      var current = state.status;
      AppError? failure;

      switch (scan) {
        case ScanWifiNetworksSuccess(networks: final visible):
          networks = visible;
        case ScanWifiNetworksFailed(error: final error):
          failure = error;
      }
      switch (status) {
        case LoadWifiStatusSuccess(status: final loaded):
          current = loaded;
        case LoadWifiStatusFailed(error: final error):
          failure ??= error;
      }

      emit(
        state.copyWith(
          networks: networks,
          status: current,
          isLoading: false,
          error: failure,
        ),
      );
    } on Object catch (error) {
      emit(state.copyWith(isLoading: false, error: UnexpectedError('$error')));
    }
  }

  /// Joins [ssid]; the passphrase, when needed, only travels to `nmcli`.
  ///
  /// Returns `null` on success or the normalized error, so the panel can react
  /// to [WifiErrorCodes.secretsRequired] by asking for the key and retrying.
  Future<AppError?> connect({required String ssid, String? password}) async {
    if (state.isLoading || state.isBusy) return null;
    emit(state.copyWith(isBusy: true, error: null));
    try {
      final output = await _connectNetwork.execute(
        ConnectWifiNetworkInput(ssid: ssid, password: password),
      );
      switch (output) {
        case ConnectWifiNetworkSuccess():
          emit(state.copyWith(isBusy: false));
          await refresh();
          return null;
        case ConnectWifiNetworkFailed(:final error):
          emit(state.copyWith(isBusy: false, error: error));
          return error;
      }
    } on Object catch (error) {
      final failure = UnexpectedError('$error');
      emit(state.copyWith(isBusy: false, error: failure));
      return failure;
    }
  }

  /// Clears the last error without touching the loaded networks.
  void clearError() {
    if (state.error == null) return;
    emit(state.copyWith(error: null));
  }

  /// Drops the active connection.
  Future<void> disconnect() async {
    if (state.isLoading || state.isBusy) return;
    emit(state.copyWith(isBusy: true, error: null));
    try {
      final output = await _disconnectWifi.execute(const DisconnectWifiInput());
      switch (output) {
        case DisconnectWifiSuccess():
          emit(state.copyWith(isBusy: false));
          await refresh();
        case DisconnectWifiFailed(:final error):
          emit(state.copyWith(isBusy: false, error: error));
      }
    } on Object catch (error) {
      emit(state.copyWith(isBusy: false, error: UnexpectedError('$error')));
    }
  }

  /// Deletes the saved NetworkManager profile [connectionName].
  Future<void> forget(String connectionName) async {
    if (state.isLoading || state.isBusy) return;
    emit(state.copyWith(isBusy: true, error: null));
    try {
      final output = await _forgetNetwork.execute(
        ForgetWifiNetworkInput(connectionName: connectionName),
      );
      switch (output) {
        case ForgetWifiNetworkSuccess():
          emit(state.copyWith(isBusy: false));
          await refresh();
        case ForgetWifiNetworkFailed(:final error):
          emit(state.copyWith(isBusy: false, error: error));
      }
    } on Object catch (error) {
      emit(state.copyWith(isBusy: false, error: UnexpectedError('$error')));
    }
  }
}
