import 'package:dry_devil/modules/sharing/entities/sharing_peer.dart';

/// Inserta o reemplaza un peer por su [SharingPeer.id] local.
final class SavePeerCommand {
  const SavePeerCommand({required this.peer});

  final SharingPeer peer;
}

/// Borra un peer por su id local.
final class DeletePeerCommand {
  const DeletePeerCommand({required this.peerId});

  final String peerId;
}

/// Lee toda la libreta de peers. El repositorio decide el orden estable.
final class FindAllPeersQuery {
  const FindAllPeersQuery();
}
