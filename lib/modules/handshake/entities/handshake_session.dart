import 'package:equatable/equatable.dart';

import 'package:dry_devil/modules/handshake/entities/wifi_access_point.dart';
import 'package:dry_devil/modules/handshake/entities/wireless_interface.dart';

/// A running hcxdumptool/airodump-ng capture.
final class HandshakeSession {
  const HandshakeSession({
    required this.pcapngPath,
    required this.hashPath,
    required this.stdoutLines,
    required this.stderrLines,
    required this.exitCode,
    required this.stop,
    this.monitorInterface,
    this.liveHashes,
  });

  final String pcapngPath;
  final String hashPath;
  final Stream<String> stdoutLines;
  final Stream<String> stderrLines;
  final Future<int> exitCode;
  final void Function() stop;

  /// Monitor interface created by `airmon-ng`, or `null` for hcx backends.
  final String? monitorInterface;

  /// Best-effort live hash probe while the capture grows.
  ///
  /// Only the airmon backend exposes it; it is `null` for hcx backends or when
  /// `hcxpcapngtool` is not installed. The final conversion stays authoritative.
  final Stream<HandshakeConversion>? liveHashes;
}

/// A running discovery phase.
///
/// hcx backends stream `rcascan` output; the airmon backend streams the
/// continuous `nmcli` discovery loop and exposes its lines to the cubit.
final class HandshakeScanSession {
  const HandshakeScanSession({
    required this.stdoutLines,
    required this.stderrLines,
    required this.exitCode,
    required this.stop,
    this.accessPoints = const [],
    this.mode = WirelessInterfaceMode.monitor,
  });

  final Stream<String> stdoutLines;
  final Stream<String> stderrLines;
  final Future<int> exitCode;
  final void Function() stop;

  /// Access points parsed eagerly, before the streams are listened to.
  final List<WifiAccessPoint> accessPoints;

  /// Interface mode reported by the discovery phase.
  final WirelessInterfaceMode mode;
}

/// Result of converting a pcapng dump to a `.22000` hash file.
final class HandshakeConversion extends Equatable {
  const HandshakeConversion({
    required this.hashCount,
    required this.eapolCount,
    required this.pmkidCount,
    required this.essidCount,
    required this.networks,
    this.capturePath,
  });

  const HandshakeConversion.empty({this.capturePath})
    : hashCount = 0,
      eapolCount = 0,
      pmkidCount = 0,
      essidCount = 0,
      networks = const [];

  final int hashCount;
  final int eapolCount;
  final int pmkidCount;
  final int essidCount;
  final List<HandshakeNetwork> networks;

  /// Raw capture kept when no converter is installed (airmon `.cap`).
  final String? capturePath;

  bool get hasHashes => hashCount > 0;

  HandshakeConversion copyWith({String? capturePath}) {
    return HandshakeConversion(
      hashCount: hashCount,
      eapolCount: eapolCount,
      pmkidCount: pmkidCount,
      essidCount: essidCount,
      networks: networks,
      capturePath: capturePath ?? this.capturePath,
    );
  }

  @override
  List<Object?> get props => [
    hashCount,
    eapolCount,
    pmkidCount,
    essidCount,
    networks,
    capturePath,
  ];
}

/// Hashes grouped by access point.
final class HandshakeNetwork extends Equatable {
  const HandshakeNetwork({
    required this.bssid,
    required this.ssid,
    required this.eapolCount,
    required this.pmkidCount,
  });

  final String bssid;
  final String ssid;
  final int eapolCount;
  final int pmkidCount;

  int get hashCount => eapolCount + pmkidCount;

  @override
  List<Object?> get props => [bssid, ssid, eapolCount, pmkidCount];
}
