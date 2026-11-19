import 'package:equatable/equatable.dart';

/// Runtime snapshot of the client WiFi connection.
///
/// Ephemeral: it is derived from `nmcli` on every read and never persisted.
/// The system profiles stay in NetworkManager; Dry Devil only lists and
/// deletes them.
final class WifiStatus extends Equatable {
  const WifiStatus({
    this.interfaceName,
    this.ssid,
    this.connected = false,
    this.ipAddress,
    this.savedConnections = const <String>[],
  });

  /// WiFi interface used by the active connection, when one exists.
  final String? interfaceName;

  /// SSID of the active connection, `null` when disconnected.
  final String? ssid;

  /// Whether a WiFi device is in the `connected` state.
  final bool connected;

  /// IPv4 address of the active connection, when known.
  ///
  /// The status read only inspects device and profile state through `nmcli`,
  /// so this field stays `null` unless a caller fills it.
  final String? ipAddress;

  /// Names of the saved WiFi profiles held by NetworkManager.
  final List<String> savedConnections;

  /// The active SSID is offered by a saved profile.
  bool get hasSavedProfile => ssid != null && savedConnections.contains(ssid);

  WifiStatus copyWith({
    String? interfaceName,
    String? ssid,
    bool? connected,
    String? ipAddress,
    List<String>? savedConnections,
  }) {
    return WifiStatus(
      interfaceName: interfaceName ?? this.interfaceName,
      ssid: ssid ?? this.ssid,
      connected: connected ?? this.connected,
      ipAddress: ipAddress ?? this.ipAddress,
      savedConnections: savedConnections ?? this.savedConnections,
    );
  }

  @override
  List<Object?> get props => [
    interfaceName,
    ssid,
    connected,
    ipAddress,
    savedConnections,
  ];
}
