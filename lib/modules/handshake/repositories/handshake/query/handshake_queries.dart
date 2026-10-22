import 'package:dry_devil/modules/handshake/entities/handshake_config.dart';
import 'package:dry_devil/modules/handshake/entities/hcx_version.dart';

/// Starts an rcascan discovery on one interface.
final class StartHandshakeScanQuery {
  const StartHandshakeScanQuery({
    required this.version,
    required this.interfaceName,
  });

  final HcxVersion version;
  final String interfaceName;
}

/// Starts a capture with one freshly generated id.
final class StartHandshakeCaptureQuery {
  const StartHandshakeCaptureQuery({
    required this.version,
    required this.config,
    required this.captureId,
  });

  final HcxVersion version;
  final HandshakeConfig config;
  final String captureId;
}

/// Converts the temporary pcapng into the persisted `.22000` file.
final class FinishHandshakeCaptureQuery {
  const FinishHandshakeCaptureQuery({
    required this.pcapngPath,
    required this.hashPath,
    this.targetBssid,
  });

  final String pcapngPath;
  final String hashPath;
  final String? targetBssid;
}

/// Restores a monitor-mode interface to managed mode and asks the network
/// manager to reconnect it.
final class RestoreManagedInterfaceQuery {
  const RestoreManagedInterfaceQuery(this.interfaceName);

  final String interfaceName;
}
