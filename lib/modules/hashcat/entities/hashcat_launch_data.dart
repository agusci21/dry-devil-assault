import 'package:equatable/equatable.dart';

import 'package:dry_devil/modules/handshake/entities/handshake_session.dart';

/// Minimal capture context handed to the future Hashcat screen.
final class HashcatLaunchData extends Equatable {
  const HashcatLaunchData({
    required this.targetLabel,
    required this.hashPath,
    required this.hashCount,
    required this.networks,
    required this.autoStopped,
  });

  final String targetLabel;
  final String? hashPath;
  final int hashCount;
  final List<HandshakeNetwork> networks;
  final bool autoStopped;

  bool get hasHashes => hashCount > 0 && hashPath != null;

  @override
  List<Object?> get props => [
    targetLabel,
    hashPath,
    hashCount,
    networks,
    autoStopped,
  ];
}
