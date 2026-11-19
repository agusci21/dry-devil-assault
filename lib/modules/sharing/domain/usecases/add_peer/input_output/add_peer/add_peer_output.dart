import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/sharing/entities/sharing_peer.dart';

/// Resultado de `AddPeer`.
sealed class AddPeerOutput {
  const AddPeerOutput();
}

final class AddPeerSuccess extends AddPeerOutput {
  const AddPeerSuccess(this.peer);

  /// Peer guardado en la libreta, marcado como confiable.
  final SharingPeer peer;
}

final class AddPeerFailed extends AddPeerOutput {
  const AddPeerFailed(this.error);

  final AppError error;
}
