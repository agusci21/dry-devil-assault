import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/wifi_client/entities/wifi_network.dart';
import 'package:dry_devil/modules/wifi_client/entities/wifi_profile_secret.dart';
import 'package:dry_devil/modules/wifi_client/entities/wifi_status.dart';
import 'package:dry_devil/modules/wifi_client/repositories/wifi_client/query/connect_wifi_network_query.dart';
import 'package:dry_devil/modules/wifi_client/repositories/wifi_client/query/disconnect_wifi_query.dart';
import 'package:dry_devil/modules/wifi_client/repositories/wifi_client/query/forget_wifi_connection_query.dart';
import 'package:dry_devil/modules/wifi_client/repositories/wifi_client/query/read_wifi_profile_secret_query.dart';
import 'package:dry_devil/modules/wifi_client/repositories/wifi_client/query/read_wifi_status_query.dart';
import 'package:dry_devil/modules/wifi_client/repositories/wifi_client/query/scan_wifi_networks_query.dart';

/// Domain contract to operate the WiFi client adapter.
///
/// Backed by NetworkManager: the profiles live in the system, not in Dry
/// Devil. The password only travels as `nmcli` argv; Dry Devil does not store
/// it. The commands run as the profile owner's session user so its keyring can
/// supply saved PSKs.
abstract interface class IWifiClientRepository {
  /// Lists visible networks, deduplicated per SSID+BSSID.
  Future<Result<List<WifiNetwork>>> scanWifiNetworks(
    ScanWifiNetworksQuery query,
  );

  /// Reads the active connection and the saved WiFi profiles.
  Future<Result<WifiStatus>> readWifiStatus(ReadWifiStatusQuery query);

  /// Reads the SSID, security and PSK of one saved profile.
  ///
  /// The PSK is returned only so it can be encrypted for a trusted peer; it
  /// must never be logged or persisted by the caller.
  Future<Result<WifiProfileSecret>> readWifiProfileSecret(
    ReadWifiProfileSecretQuery query,
  );

  /// Joins a network; the password is forwarded to `nmcli` only.
  Future<Result<void>> connectWifiNetwork(ConnectWifiNetworkQuery query);

  /// Drops the active connection on the resolved WiFi interface.
  Future<Result<void>> disconnectWifi(DisconnectWifiQuery query);

  /// Deletes a saved profile from NetworkManager.
  Future<Result<void>> forgetWifiConnection(ForgetWifiConnectionQuery query);
}
