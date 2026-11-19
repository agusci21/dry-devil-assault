// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Composition root compartido de `sharing`.
//
// Construye el grafo completo (stores Hive, repositorios, servicios, casos de
// uso y operaciones del catálogo) sin `package:flutter`: lo pueden usar tanto
// la app de escritorio como el daemon headless (`dart compile exe`).
//
// El llamador decide las integraciones de filesystem (`ISharingFiles`,
// `IDeviceIdentity`, `IHcxCaptureFiles`, `IHashcatFiles`) y los repositorios de
// historial; la app les pasa las variantes con `path_provider` y el daemon las
// variantes `Directory*`. Este archivo no registra nada en DI: eso queda en
// `ioc_manager.dart` y `remote_ui_composition.dart`.
import 'package:dry_devil/core/logging/i_app_logger.dart';
import 'package:dry_devil/core/logging/noop_app_logger.dart';
import 'package:dry_devil/integrations/device/i_device_identity.dart';
import 'package:dry_devil/integrations/hashcat/i_hashcat_files.dart';
import 'package:dry_devil/integrations/hcx_output/i_hcx_capture_files.dart';
import 'package:dry_devil/integrations/sharing/i_sharing_files.dart';
import 'package:dry_devil/integrations/storage/hive_sharing_bundles_store.dart';
import 'package:dry_devil/integrations/storage/hive_sharing_imports_store.dart';
import 'package:dry_devil/integrations/storage/hive_sharing_peers_store.dart';
import 'package:dry_devil/integrations/storage/hive_sharing_results_store.dart';
import 'package:dry_devil/modules/control_api/services/operations/i_control_operation.dart';
import 'package:dry_devil/modules/control_api/services/operations/sharing/sharing_bundles_operation.dart';
import 'package:dry_devil/modules/control_api/services/operations/sharing/sharing_export_operation.dart';
import 'package:dry_devil/modules/control_api/services/operations/sharing/sharing_import_operation.dart';
import 'package:dry_devil/modules/control_api/services/operations/sharing/sharing_incoming_operation.dart';
import 'package:dry_devil/modules/control_api/services/operations/sharing/sharing_peers_add_operation.dart';
import 'package:dry_devil/modules/control_api/services/operations/sharing/sharing_peers_bundles_operation.dart';
import 'package:dry_devil/modules/control_api/services/operations/sharing/sharing_peers_fetch_operation.dart';
import 'package:dry_devil/modules/control_api/services/operations/sharing/sharing_peers_list_operation.dart';
import 'package:dry_devil/modules/control_api/services/operations/sharing/sharing_peers_ping_operation.dart';
import 'package:dry_devil/modules/control_api/services/operations/sharing/sharing_peers_remove_operation.dart';
import 'package:dry_devil/modules/control_api/services/operations/sharing/sharing_peers_send_operation.dart';
import 'package:dry_devil/modules/control_api/services/operations/sharing/sharing_results_operation.dart';
import 'package:dry_devil/modules/handshake/repositories/handshake_history/i_handshake_history_repository.dart';
import 'package:dry_devil/modules/hashcat/repositories/hashcat/i_hashcat_repository.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/add_peer/add_peer_use_case.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/add_peer/i_add_peer_use_case.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/export_bundle/export_bundle_use_case.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/export_bundle/i_export_bundle_use_case.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/fetch_bundle/fetch_bundle_use_case.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/fetch_bundle/i_fetch_bundle_use_case.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/import_bundle/i_import_bundle_use_case.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/import_bundle/import_bundle_use_case.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/list_bundles/i_list_bundles_use_case.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/list_bundles/list_bundles_use_case.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/list_cracked_networks/i_list_cracked_networks_use_case.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/list_cracked_networks/list_cracked_networks_use_case.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/list_incoming_bundles/i_list_incoming_bundles_use_case.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/list_incoming_bundles/list_incoming_bundles_use_case.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/list_peers/i_list_peers_use_case.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/list_peers/list_peers_use_case.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/list_remote_bundles/i_list_remote_bundles_use_case.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/list_remote_bundles/list_remote_bundles_use_case.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/ping_peer/i_ping_peer_use_case.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/ping_peer/ping_peer_use_case.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/remove_peer/i_remove_peer_use_case.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/remove_peer/remove_peer_use_case.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/send_bundle/i_send_bundle_use_case.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/send_bundle/send_bundle_use_case.dart';
import 'package:dry_devil/modules/sharing/repositories/sharing_bundles/sharing_bundles_repository.dart';
import 'package:dry_devil/modules/sharing/repositories/sharing_imports/sharing_imports_repository.dart';
import 'package:dry_devil/modules/sharing/repositories/sharing_peers/sharing_peers_repository.dart';
import 'package:dry_devil/modules/sharing/repositories/sharing_results/sharing_results_repository.dart';
import 'package:dry_devil/modules/sharing/services/artifacts/artifact_transfer_service.dart';
import 'package:dry_devil/modules/sharing/services/artifacts/i_artifact_transfer_service.dart';
import 'package:dry_devil/modules/sharing/services/bundle/bundle_service.dart';
import 'package:dry_devil/modules/sharing/services/bundle/i_bundle_service.dart';
import 'package:dry_devil/modules/sharing/services/peer/i_peer_client_service.dart';
import 'package:dry_devil/modules/sharing/services/peer/peer_client_service.dart';

/// Grafo ensamblado de `sharing`: casos de uso y operaciones listos para
/// inyectar en un cubit, en el registry del control o en la UI remota.
final class SharingGraph {
  const SharingGraph({
    required this.files,
    required this.identity,
    required this.artifacts,
    required this.peers,
    required this.exportBundle,
    required this.importBundle,
    required this.listIncoming,
    required this.listBundles,
    required this.listResults,
    required this.addPeer,
    required this.listPeers,
    required this.removePeer,
    required this.pingPeer,
    required this.sendBundle,
    required this.listRemoteBundles,
    required this.fetchBundle,
    required this.operations,
  });

  final ISharingFiles files;
  final IDeviceIdentity identity;
  final IArtifactTransferService artifacts;
  final IPeerClientService peers;
  final IExportBundleUseCase exportBundle;
  final IImportBundleUseCase importBundle;
  final IListIncomingBundlesUseCase listIncoming;
  final IListBundlesUseCase listBundles;
  final IListCrackedNetworksUseCase listResults;
  final IAddPeerUseCase addPeer;
  final IListPeersUseCase listPeers;
  final IRemovePeerUseCase removePeer;
  final IPingPeerUseCase pingPeer;
  final ISendBundleUseCase sendBundle;
  final IListRemoteBundlesUseCase listRemoteBundles;
  final IFetchBundleUseCase fetchBundle;

  /// Las 12 acciones del catálogo `sharing.*`, con el mismo caso de uso.
  final List<IControlOperation> operations;
}

/// Construye el grafo de `sharing` sobre las integraciones recibidas.
///
/// Los stores Hive se abren de forma lazy: el llamador debe haber inicializado
/// Hive (`Hive.init`) antes de ejecutar una operación. [IDeviceIdentity] y
/// [ISharingFiles] son la única diferencia entre la app y el daemon.
SharingGraph buildSharingGraph({
  required ISharingFiles files,
  required IDeviceIdentity identity,
  required IHcxCaptureFiles hcx,
  required IHashcatFiles hashcatFiles,
  required IHandshakeHistoryRepository handshakes,
  required IHashcatRepository hashcat,
  IAppLogger logger = const NoopAppLogger(),
}) {
  final peersRepository = SharingPeersRepository(
    store: const HiveSharingPeersStore(),
    logger: logger,
  );
  final bundlesRepository = SharingBundlesRepository(
    store: const HiveSharingBundlesStore(),
    logger: logger,
  );
  final resultsRepository = SharingResultsRepository(
    store: const HiveSharingResultsStore(),
    logger: logger,
  );
  final importsRepository = SharingImportsRepository(
    store: const HiveSharingImportsStore(),
    logger: logger,
  );

  final IBundleService bundleService = BundleService(files: files);
  final IPeerClientService peerClient = PeerClientService();
  final IArtifactTransferService artifacts = ArtifactTransferService(
    files: files,
    bundles: bundlesRepository,
  );

  final IImportBundleUseCase importBundle = ImportBundleUseCase(
    bundles: bundleService,
    hcx: hcx,
    history: handshakes,
    hashcat: hashcat,
    hashcatFiles: hashcatFiles,
    imports: importsRepository,
    bundlesHistory: bundlesRepository,
    results: resultsRepository,
    files: files,
  );
  final IExportBundleUseCase exportBundle = ExportBundleUseCase(
    handshakes: handshakes,
    hashcat: hashcat,
    bundles: bundleService,
    files: files,
    history: bundlesRepository,
    identity: identity,
  );
  final IListIncomingBundlesUseCase listIncoming = ListIncomingBundlesUseCase(
    files: files,
    repository: bundlesRepository,
  );
  final IListBundlesUseCase listBundles = ListBundlesUseCase(
    repository: bundlesRepository,
  );
  final IListCrackedNetworksUseCase listResults = ListCrackedNetworksUseCase(
    repository: resultsRepository,
  );
  final IAddPeerUseCase addPeer = AddPeerUseCase(repository: peersRepository);
  final IListPeersUseCase listPeers = ListPeersUseCase(
    repository: peersRepository,
  );
  final IRemovePeerUseCase removePeer = RemovePeerUseCase(
    repository: peersRepository,
  );
  final IPingPeerUseCase pingPeer = PingPeerUseCase(
    repository: peersRepository,
    client: peerClient,
  );
  final ISendBundleUseCase sendBundle = SendBundleUseCase(
    peers: peersRepository,
    bundles: bundlesRepository,
    client: peerClient,
    files: files,
  );
  final IListRemoteBundlesUseCase listRemoteBundles = ListRemoteBundlesUseCase(
    repository: peersRepository,
    client: peerClient,
  );
  final IFetchBundleUseCase fetchBundle = FetchBundleUseCase(
    peers: peersRepository,
    client: peerClient,
    files: files,
    imports: importBundle,
  );

  final operations = List<IControlOperation>.unmodifiable(<IControlOperation>[
    SharingExportOperation(exportBundle),
    SharingImportOperation(importBundle),
    SharingIncomingOperation(listIncoming),
    SharingBundlesOperation(listBundles),
    SharingResultsOperation(listResults),
    SharingPeersAddOperation(addPeer),
    SharingPeersListOperation(listPeers),
    SharingPeersRemoveOperation(removePeer),
    SharingPeersPingOperation(pingPeer),
    SharingPeersSendOperation(sendBundle),
    SharingPeersBundlesOperation(listRemoteBundles),
    SharingPeersFetchOperation(fetchBundle),
  ]);

  return SharingGraph(
    files: files,
    identity: identity,
    artifacts: artifacts,
    peers: peerClient,
    exportBundle: exportBundle,
    importBundle: importBundle,
    listIncoming: listIncoming,
    listBundles: listBundles,
    listResults: listResults,
    addPeer: addPeer,
    listPeers: listPeers,
    removePeer: removePeer,
    pingPeer: pingPeer,
    sendBundle: sendBundle,
    listRemoteBundles: listRemoteBundles,
    fetchBundle: fetchBundle,
    operations: operations,
  );
}
