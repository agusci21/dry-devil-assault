import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/sharing/entities/sharing_peer.dart';

/// Resultado de `ListPeers`.
sealed class ListPeersOutput {
  const ListPeersOutput();
}

final class ListPeersSuccess extends ListPeersOutput {
  const ListPeersSuccess(this.peers);

  /// Libreta en el orden estable que decide el repositorio.
  final List<SharingPeer> peers;
}

final class ListPeersFailed extends ListPeersOutput {
  const ListPeersFailed(this.error);

  final AppError error;
}
