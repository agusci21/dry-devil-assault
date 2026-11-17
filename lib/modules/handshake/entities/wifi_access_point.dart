import 'package:equatable/equatable.dart';

/// Access point discovered by the rcascan phase.
final class WifiAccessPoint extends Equatable {
  const WifiAccessPoint({
    required this.bssid,
    required this.ssid,
    required this.channel,
    required this.frequencyMhz,
    required this.signalDbm,
    this.security = 'desconocida',
  });

  /// Normalized as `aa:bb:cc:dd:ee:ff`.
  final String bssid;
  final String ssid;
  final int channel;
  final int frequencyMhz;
  final int signalDbm;
  final String security;

  bool get isFiveGhz => frequencyMhz >= 4900 && frequencyMhz < 5925;

  bool get isHidden => ssid.trim().isEmpty;

  String get displayName => isHidden ? '(red oculta)' : ssid;

  String get signalLabel => '$signalDbm dBm';

  String get bandLabel => isFiveGhz ? '5 GHz' : '2,4 GHz';

  /// BSSID without separators, as hcxdumptool and hashcat expect it.
  String get compactBssid =>
      bssid.replaceAll(':', '').replaceAll('-', '').toLowerCase();

  String get summary => 'canal $channel · $bandLabel · $signalLabel';

  WifiAccessPoint copyWith({
    String? bssid,
    String? ssid,
    int? channel,
    int? frequencyMhz,
    int? signalDbm,
    String? security,
  }) {
    return WifiAccessPoint(
      bssid: bssid ?? this.bssid,
      ssid: ssid ?? this.ssid,
      channel: channel ?? this.channel,
      frequencyMhz: frequencyMhz ?? this.frequencyMhz,
      signalDbm: signalDbm ?? this.signalDbm,
      security: security ?? this.security,
    );
  }

  @override
  List<Object?> get props => [
    bssid,
    ssid,
    channel,
    frequencyMhz,
    signalDbm,
    security,
  ];
}
