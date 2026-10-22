import 'package:equatable/equatable.dart';

/// A running hcxdumptool capture.
final class HandshakeSession {
  const HandshakeSession({
    required this.pcapngPath,
    required this.hashPath,
    required this.stdoutLines,
    required this.stderrLines,
    required this.exitCode,
    required this.stop,
  });

  final String pcapngPath;
  final String hashPath;
  final Stream<String> stdoutLines;
  final Stream<String> stderrLines;
  final Future<int> exitCode;
  final void Function() stop;
}

/// A running rcascan discovery process.
final class HandshakeScanSession {
  const HandshakeScanSession({
    required this.stdoutLines,
    required this.stderrLines,
    required this.exitCode,
    required this.stop,
  });

  final Stream<String> stdoutLines;
  final Stream<String> stderrLines;
  final Future<int> exitCode;
  final void Function() stop;
}

/// Result of converting a pcapng dump to a `.22000` hash file.
final class HandshakeConversion extends Equatable {
  const HandshakeConversion({
    required this.hashCount,
    required this.eapolCount,
    required this.pmkidCount,
    required this.essidCount,
    required this.networks,
  });

  const HandshakeConversion.empty()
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

  bool get hasHashes => hashCount > 0;

  @override
  List<Object?> get props => [
    hashCount,
    eapolCount,
    pmkidCount,
    essidCount,
    networks,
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
