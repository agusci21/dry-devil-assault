import 'package:dry_devil/modules/handshake/entities/handshake_backend.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_config.dart';

final class StartHandshakeCaptureInput {
  const StartHandshakeCaptureInput({
    required this.backend,
    required this.config,
    required this.captureId,
  });

  final HandshakeBackend backend;
  final HandshakeConfig config;
  final String captureId;
}
