import 'package:dry_devil/modules/handshake/entities/handshake_backend.dart';

final class ScanAccessPointsInput {
  const ScanAccessPointsInput({
    required this.backend,
    required this.interfaceName,
  });

  final HandshakeBackend backend;
  final String interfaceName;
}
