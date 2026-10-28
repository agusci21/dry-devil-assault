import 'package:dry_devil/modules/handshake/entities/handshake_backend.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_config.dart';

/// Starts a discovery with the selected capture backend.
final class StartHandshakeScanQuery {
  const StartHandshakeScanQuery({
    required this.backend,
    required this.interfaceName,
  });

  final HandshakeBackend backend;
  final String interfaceName;
}

/// Starts a capture with one freshly generated id.
final class StartHandshakeCaptureQuery {
  const StartHandshakeCaptureQuery({
    required this.backend,
    required this.config,
    required this.captureId,
  });

  final HandshakeBackend backend;
  final HandshakeConfig config;
  final String captureId;
}

/// Converts the temporary capture into the persisted `.22000` file.
final class FinishHandshakeCaptureQuery {
  const FinishHandshakeCaptureQuery({
    required this.backend,
    required this.interfaceName,
    required this.pcapngPath,
    required this.hashPath,
    this.monitorInterface,
    this.targetBssid,
    this.canConvert = true,
  });

  final HandshakeBackend backend;
  final String interfaceName;
  final String pcapngPath;
  final String hashPath;
  final String? monitorInterface;
  final String? targetBssid;

  /// `false` when `hcxpcapngtool` is missing; the raw `.cap` must be kept.
  final bool canConvert;
}

/// Restores a monitor-mode interface to managed mode and asks the network
/// manager to reconnect it.
final class RestoreManagedInterfaceQuery {
  const RestoreManagedInterfaceQuery(this.interfaceName);

  final String interfaceName;
}
