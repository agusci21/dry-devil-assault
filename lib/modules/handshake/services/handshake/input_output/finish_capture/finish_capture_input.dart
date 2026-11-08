import 'package:dry_devil/modules/handshake/entities/handshake_backend.dart';

final class FinishHandshakeCaptureInput {
  const FinishHandshakeCaptureInput({
    required this.backend,
    required this.interfaceName,
    required this.pcapngPath,
    required this.hashPath,
    this.monitorInterface,
    this.targetBssid,
    this.canConvert = true,
    this.keepRawCapture = false,
  });

  final HandshakeBackend backend;
  final String interfaceName;
  final String pcapngPath;
  final String hashPath;
  final String? monitorInterface;
  final String? targetBssid;

  /// `false` when `hcxpcapngtool` is missing; the raw `.cap` must be kept.
  final bool canConvert;

  /// Keeps the raw dump even when conversion produced hashes.
  final bool keepRawCapture;
}
