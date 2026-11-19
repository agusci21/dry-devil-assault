import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/sharing/domain/pairing_uri.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/add_peer/i_add_peer_use_case.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/add_peer/input_output/add_peer/add_peer_input.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/add_peer/input_output/add_peer/add_peer_output.dart';
import 'package:dry_devil/modules/sharing/entities/sharing_peer.dart';
import 'package:dry_devil/modules/sharing/repositories/sharing_peers/i_sharing_peers_repository.dart';
import 'package:dry_devil/modules/sharing/repositories/sharing_peers/query/sharing_peer_queries.dart';

const String _codePairingUriInvalid = 'sharing_pairing_uri_invalid';
const String _codePeerInvalid = 'sharing_peer_invalid';

/// `IAddPeerUseCase` implementation.
///
/// Decide el origen de los datos (enlace de pareo o campos manuales), genera el
/// id local y delega la persistencia en el repositorio. Sin `dart:io` y sin
/// autoconxión: el peer queda en la libreta hasta que el operador lo use.
final class AddPeerUseCase implements IAddPeerUseCase {
  AddPeerUseCase({required ISharingPeersRepository repository})
    : _repository = repository;

  final ISharingPeersRepository _repository;

  @override
  Future<AddPeerOutput> execute(AddPeerInput input) async {
    final rawUri = input.pairingUri?.trim() ?? '';

    final String host;
    final int port;
    final String token;
    final bool tls;
    if (rawUri.isNotEmpty) {
      final parsed = parsePairingUri(rawUri);
      if (parsed == null) {
        return const AddPeerFailed(InvalidOperation(_codePairingUriInvalid));
      }
      host = parsed.host;
      port = parsed.port;
      token = parsed.token;
      tls = parsed.tls;
    } else {
      final manualHost = input.host?.trim() ?? '';
      final manualToken = input.token?.trim() ?? '';
      final manualPort = input.port;
      if (manualHost.isEmpty ||
          manualToken.isEmpty ||
          manualPort == null ||
          manualPort < 1 ||
          manualPort > 65535) {
        return const AddPeerFailed(InvalidOperation(_codePeerInvalid));
      }
      host = manualHost;
      port = manualPort;
      token = manualToken;
      tls = input.tls;
    }

    final now = DateTime.now().toUtc();
    final peerId = 'peer-${now.microsecondsSinceEpoch}';
    final peer = SharingPeer(
      id: peerId,
      deviceId: peerId,
      deviceLabel: input.label ?? '',
      address: host,
      port: port,
      token: token,
      tls: tls,
      transport: input.transport,
      pairedAt: now,
      trusted: true,
    );

    final saved = await _repository.save(SavePeerCommand(peer: peer));
    if (saved is Failure<bool>) {
      return AddPeerFailed(saved.error);
    }
    return AddPeerSuccess(peer);
  }
}
