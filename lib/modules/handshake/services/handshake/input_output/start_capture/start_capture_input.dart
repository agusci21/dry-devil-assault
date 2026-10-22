import 'package:dry_devil/modules/handshake/entities/handshake_config.dart';
import 'package:dry_devil/modules/handshake/entities/hcx_version.dart';

final class StartHandshakeCaptureInput {
  const StartHandshakeCaptureInput({
    required this.version,
    required this.config,
    required this.captureId,
  });

  final HcxVersion version;
  final HandshakeConfig config;
  final String captureId;
}
