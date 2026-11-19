import 'package:equatable/equatable.dart';

/// A WiFi network visible to the client adapter.
///
/// Ephemeral: it is built from one `nmcli device wifi list` scan and never
/// persisted. The saved flag reflects whether NetworkManager already has a
/// profile for the SSID; the password is never part of this entity.
final class WifiNetwork extends Equatable {
  const WifiNetwork({
    required this.ssid,
    required this.bssid,
    required this.signal,
    this.security = '',
    this.channel,
    this.inUse = false,
    this.saved = false,
  });

  /// Network name as reported by `nmcli`. Empty means a hidden network.
  final String ssid;

  /// Access point address (`aa:bb:cc:dd:ee:ff`); one per BSSID.
  final String bssid;

  /// Signal quality in percent (`0..100`), as reported by NetworkManager.
  final int signal;

  /// Security summary (`WPA2`, `WPA2 WPA3`, …). Empty means an open network.
  final String security;

  /// Channel reported by `nmcli`, when available.
  final int? channel;

  /// Whether this BSSID is the one currently in use.
  final bool inUse;

  /// Whether NetworkManager already has a saved profile for this SSID.
  final bool saved;

  /// An open network accepts a connection without a password.
  bool get isOpen => security.isEmpty;

  /// Joining needs the operator to type a passphrase: the network is secured
  /// and NetworkManager does not hold a profile for it yet.
  bool get needsPassphrase => !saved && !isOpen;

  WifiNetwork copyWith({
    String? ssid,
    String? bssid,
    int? signal,
    String? security,
    int? channel,
    bool? inUse,
    bool? saved,
  }) {
    return WifiNetwork(
      ssid: ssid ?? this.ssid,
      bssid: bssid ?? this.bssid,
      signal: signal ?? this.signal,
      security: security ?? this.security,
      channel: channel ?? this.channel,
      inUse: inUse ?? this.inUse,
      saved: saved ?? this.saved,
    );
  }

  @override
  List<Object?> get props => [
    ssid,
    bssid,
    signal,
    security,
    channel,
    inUse,
    saved,
  ];
}
