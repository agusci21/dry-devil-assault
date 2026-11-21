import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/wifi_client/repositories/wifi_client/i_wifi_client_repository.dart';
import 'package:dry_devil/modules/wifi_client/repositories/wifi_client/query/connect_wifi_network_query.dart';
import 'package:dry_devil/modules/wifi_client/repositories/wifi_client/query/disconnect_wifi_query.dart';
import 'package:dry_devil/modules/wifi_client/repositories/wifi_client/query/forget_wifi_connection_query.dart';
import 'package:dry_devil/modules/wifi_client/repositories/wifi_client/query/read_wifi_profile_secret_query.dart';
import 'package:dry_devil/modules/wifi_client/repositories/wifi_client/query/read_wifi_status_query.dart';
import 'package:dry_devil/modules/wifi_client/repositories/wifi_client/query/scan_wifi_networks_query.dart';
import 'package:dry_devil/modules/wifi_client/services/wifi_client/i_wifi_client_service.dart';
import 'package:dry_devil/modules/wifi_client/services/wifi_client/input_output/connect_wifi_network/connect_wifi_network_input.dart';
import 'package:dry_devil/modules/wifi_client/services/wifi_client/input_output/connect_wifi_network/connect_wifi_network_output.dart';
import 'package:dry_devil/modules/wifi_client/services/wifi_client/input_output/disconnect_wifi/disconnect_wifi_input.dart';
import 'package:dry_devil/modules/wifi_client/services/wifi_client/input_output/disconnect_wifi/disconnect_wifi_output.dart';
import 'package:dry_devil/modules/wifi_client/services/wifi_client/input_output/forget_wifi_network/forget_wifi_network_input.dart';
import 'package:dry_devil/modules/wifi_client/services/wifi_client/input_output/forget_wifi_network/forget_wifi_network_output.dart';
import 'package:dry_devil/modules/wifi_client/services/wifi_client/input_output/read_wifi_profile_secret/read_wifi_profile_secret_input.dart';
import 'package:dry_devil/modules/wifi_client/services/wifi_client/input_output/read_wifi_profile_secret/read_wifi_profile_secret_output.dart';
import 'package:dry_devil/modules/wifi_client/services/wifi_client/input_output/read_wifi_status/read_wifi_status_input.dart';
import 'package:dry_devil/modules/wifi_client/services/wifi_client/input_output/read_wifi_status/read_wifi_status_output.dart';
import 'package:dry_devil/modules/wifi_client/services/wifi_client/input_output/scan_wifi_networks/scan_wifi_networks_input.dart';
import 'package:dry_devil/modules/wifi_client/services/wifi_client/input_output/scan_wifi_networks/scan_wifi_networks_output.dart';

/// `IWifiClientService` implementation.
///
/// Delegates to NetworkManager through [IWifiClientRepository] and validates
/// only its own inputs: the passphrase never leaves this boundary, so it is
/// not persisted, logged nor returned.
final class WifiClientService implements IWifiClientService {
  WifiClientService({required IWifiClientRepository repository})
    : _repository = repository;

  /// The SSID cannot be empty: NetworkManager would reject the profile.
  static const String ssidRequiredCode = 'wifi_ssid_required';

  /// A profile name is required to forget a saved connection.
  static const String connectionNameRequiredCode =
      'wifi_connection_name_required';

  final IWifiClientRepository _repository;

  @override
  Future<ScanWifiNetworksOutput> scanNetworks(
    ScanWifiNetworksInput input,
  ) async {
    final result = await _repository.scanWifiNetworks(
      ScanWifiNetworksQuery(interfaceName: _clean(input.interfaceName)),
    );
    return result.fold(
      onSuccess: ScanWifiNetworksSuccess.new,
      onFailure: ScanWifiNetworksFailed.new,
    );
  }

  @override
  Future<ReadWifiStatusOutput> readStatus(ReadWifiStatusInput input) async {
    final result = await _repository.readWifiStatus(
      ReadWifiStatusQuery(interfaceName: _clean(input.interfaceName)),
    );
    return result.fold(
      onSuccess: ReadWifiStatusSuccess.new,
      onFailure: ReadWifiStatusFailed.new,
    );
  }

  @override
  Future<ReadWifiProfileSecretOutput> readProfileSecret(
    ReadWifiProfileSecretInput input,
  ) async {
    final connectionName = input.connectionName.trim();
    if (connectionName.isEmpty) {
      return const ReadWifiProfileSecretFailed(
        InvalidOperation(connectionNameRequiredCode),
      );
    }
    final result = await _repository.readWifiProfileSecret(
      ReadWifiProfileSecretQuery(connectionName: connectionName),
    );
    return result.fold(
      onSuccess: ReadWifiProfileSecretSuccess.new,
      onFailure: ReadWifiProfileSecretFailed.new,
    );
  }

  @override
  Future<ConnectWifiNetworkOutput> connect(
    ConnectWifiNetworkInput input,
  ) async {
    final ssid = input.ssid.trim();
    if (ssid.isEmpty) {
      return const ConnectWifiNetworkFailed(InvalidOperation(ssidRequiredCode));
    }
    final result = await _repository.connectWifiNetwork(
      ConnectWifiNetworkQuery(
        ssid: ssid,
        // Open networks have no passphrase; an empty field means the same.
        password: _optional(input.password),
        interfaceName: _clean(input.interfaceName),
      ),
    );
    return result.fold(
      onSuccess: (_) => const ConnectWifiNetworkSuccess(),
      onFailure: ConnectWifiNetworkFailed.new,
    );
  }

  @override
  Future<DisconnectWifiOutput> disconnect(DisconnectWifiInput input) async {
    final result = await _repository.disconnectWifi(
      DisconnectWifiQuery(interfaceName: _clean(input.interfaceName)),
    );
    return result.fold(
      onSuccess: (_) => const DisconnectWifiSuccess(),
      onFailure: DisconnectWifiFailed.new,
    );
  }

  @override
  Future<ForgetWifiNetworkOutput> forget(ForgetWifiNetworkInput input) async {
    final connectionName = input.connectionName.trim();
    if (connectionName.isEmpty) {
      return const ForgetWifiNetworkFailed(
        InvalidOperation(connectionNameRequiredCode),
      );
    }
    final result = await _repository.forgetWifiConnection(
      ForgetWifiConnectionQuery(connectionName: connectionName),
    );
    return result.fold(
      onSuccess: (_) => const ForgetWifiNetworkSuccess(),
      onFailure: ForgetWifiNetworkFailed.new,
    );
  }

  /// Returns the trimmed value, or `null` when it is empty.
  static String? _clean(String? value) {
    if (value == null) return null;
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  /// Returns the passphrase unchanged (spaces are meaningful), or `null` when
  /// the operator left it empty for an open network.
  static String? _optional(String? value) {
    if (value == null || value.isEmpty) return null;
    return value;
  }
}
