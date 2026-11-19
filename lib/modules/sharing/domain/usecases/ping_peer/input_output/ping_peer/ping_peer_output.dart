import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/sharing/services/peer/input_output/peer_models.dart';

/// Resultado de `PingPeer`.
sealed class PingPeerOutput {
  const PingPeerOutput();
}

final class PingPeerSuccess extends PingPeerOutput {
  const PingPeerSuccess(this.info);

  /// Identidad y versión que anunció el peer en `/v1/health`.
  final PeerInfo info;
}

final class PingPeerFailed extends PingPeerOutput {
  const PingPeerFailed(this.error);

  final AppError error;
}
