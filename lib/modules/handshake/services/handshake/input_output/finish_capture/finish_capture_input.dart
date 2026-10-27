import 'package:dry_devil/modules/handshake/entities/handshake_backend.dart';

final class FinishHandshakeCaptureInput {
  const FinishHandshakeCaptureInput({
    required this.backend,
    required this.interfaceName,
    required this.pcapngPath,
    required this.hashPath,
    this.monitorInterface,
    this.targetBssid,
  });

  final HandshakeBackend backend;
  final String interfaceName;
  final String pcapngPath;
  final String hashPath;
  final String? monitorInterface;
  final String? targetBssid;
}
