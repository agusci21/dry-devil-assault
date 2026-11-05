import 'package:equatable/equatable.dart';

/// Persistent configuration of the device's own WiFi hotspot.
///
/// The operator owns the credentials and the radio settings. The password is
/// stored verbatim because the runtime script needs it to build
/// `hostapd.conf`; it is never logged.
final class HotspotConfig extends Equatable {
  const HotspotConfig({
    this.ssid = '',
    this.password = '',
    this.hidden = true,
    this.enabled = false,
    this.interfaceName = defaultInterfaceName,
    this.channel = defaultChannel,
    this.ipAddress = defaultIpAddress,
    this.prefixLength = defaultPrefixLength,
  });

  /// Builds a config from a persisted document.
  ///
  /// Missing or malformed values fall back to the defaults instead of throwing,
  /// so an older or corrupted Hive document never breaks the feature.
  factory HotspotConfig.fromMap(Map<String, Object?>? raw) {
    if (raw == null) return const HotspotConfig();
    return HotspotConfig(
      ssid: _string(raw['ssid']),
      password: _string(raw['password']),
      hidden: _bool(raw['hidden'], fallback: true),
      enabled: _bool(raw['enabled'], fallback: false),
      interfaceName: _stringOr(raw['interfaceName'], defaultInterfaceName),
      channel: _intInRange(raw['channel'], 1, 14, defaultChannel),
      ipAddress: _stringOr(raw['ipAddress'], defaultIpAddress),
      prefixLength: _intInRange(
        raw['prefixLength'],
        1,
        32,
        defaultPrefixLength,
      ),
    );
  }

  static const String defaultInterfaceName = 'wlan0';
  static const int defaultChannel = 6;
  static const String defaultIpAddress = '10.42.0.1';
  static const int defaultPrefixLength = 24;

  /// Default port of the control API exposed over the hotspot.
  static const int defaultControlPort = 8766;

  /// Network name advertised by `hostapd`.
  final String ssid;

  /// WPA2 passphrase written to `hostapd.conf` (`8..63` characters).
  final String password;

  /// Whether the SSID is hidden (`ignore_broadcast_ssid=1`).
  final bool hidden;

  /// Last requested state. The authoritative runtime state is
  /// [HotspotStatus.running].
  final bool enabled;

  /// Wireless interface used by the access point.
  final String interfaceName;

  /// 2.4 GHz channel.
  final int channel;

  /// Gateway address assigned to the interface.
  final String ipAddress;

  /// CIDR prefix length of [ipAddress].
  final int prefixLength;

  /// Whether both credentials are present and usable.
  bool get hasCredentials => ssid.isNotEmpty && password.isNotEmpty;

  /// QR payload the operator can scan to join the hotspot.
  ///
  /// Special characters (`\ ; , : "`) are escaped as required by the WiFi QR
  /// format. `H` follows the hidden-network flag.
  String get wifiQrPayload {
    final hiddenValue = hidden ? 'true' : 'false';
    return 'WIFI:T:WPA;S:${_escapeQr(ssid)};'
        'P:${_escapeQr(password)};H:$hiddenValue;;';
  }

  /// Control API endpoint reachable from a hotspot client.
  Uri get controlUri =>
      Uri(scheme: 'http', host: ipAddress, port: defaultControlPort);

  /// Pairing URI without a token; useful for previews.
  Uri get pairingUri => toPairingUri();

  /// Pairing URI consumed by the mobile/desktop client.
  Uri toPairingUri({
    int port = defaultControlPort,
    bool tls = false,
    String token = '',
  }) {
    return Uri(
      scheme: 'drydevil',
      host: 'pair',
      queryParameters: <String, String>{
        'v': '1',
        'host': ipAddress,
        'port': '$port',
        'tls': tls ? '1' : '0',
        'token': token,
      },
    );
  }

  /// Serializes the config for Hive (JSON-like map only).
  Map<String, Object?> toMap() {
    return <String, Object?>{
      'ssid': ssid,
      'password': password,
      'hidden': hidden,
      'enabled': enabled,
      'interfaceName': interfaceName,
      'channel': channel,
      'ipAddress': ipAddress,
      'prefixLength': prefixLength,
    };
  }

  HotspotConfig copyWith({
    String? ssid,
    String? password,
    bool? hidden,
    bool? enabled,
    String? interfaceName,
    int? channel,
    String? ipAddress,
    int? prefixLength,
  }) {
    return HotspotConfig(
      ssid: ssid ?? this.ssid,
      password: password ?? this.password,
      hidden: hidden ?? this.hidden,
      enabled: enabled ?? this.enabled,
      interfaceName: interfaceName ?? this.interfaceName,
      channel: channel ?? this.channel,
      ipAddress: ipAddress ?? this.ipAddress,
      prefixLength: prefixLength ?? this.prefixLength,
    );
  }

  static String _string(Object? value) => value is String ? value : '';

  static String _stringOr(Object? value, String fallback) {
    final parsed = _string(value).trim();
    return parsed.isEmpty ? fallback : parsed;
  }

  static bool _bool(Object? value, {required bool fallback}) {
    if (value is bool) return value;
    if (value is int) return value != 0;
    if (value is String) {
      final normalized = value.trim().toLowerCase();
      if (normalized == 'true' || normalized == '1') return true;
      if (normalized == 'false' || normalized == '0') return false;
    }
    return fallback;
  }

  static int _intInRange(Object? value, int min, int max, int fallback) {
    final parsed = value is int
        ? value
        : value is String
        ? int.tryParse(value.trim())
        : null;
    if (parsed == null || parsed < min || parsed > max) return fallback;
    return parsed;
  }

  static String _escapeQr(String value) {
    final buffer = StringBuffer();
    for (final character in value.split('')) {
      if (character == '\\' ||
          character == ';' ||
          character == ',' ||
          character == ':' ||
          character == '"') {
        buffer.write(r'\');
      }
      buffer.write(character);
    }
    return buffer.toString();
  }

  @override
  List<Object?> get props => [
    ssid,
    password,
    hidden,
    enabled,
    interfaceName,
    channel,
    ipAddress,
    prefixLength,
  ];
}
