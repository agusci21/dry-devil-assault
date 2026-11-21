// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Composition root puro del UI remoto y del registro de operaciones.
//
// Lo usa el daemon headless (`tool/control/main.dart`); el kiosco arma las
// mismas pantallas desde `ioc_manager.dart`. No importa Flutter, cubits ni
// `ioc_manager.dart` para que `dart compile exe` siga funcionando sin display.
import 'dart:async';

import 'package:dry_devil/core/logging/i_app_logger.dart';
import 'package:dry_devil/core/logging/noop_app_logger.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/infrastructure/sharing_composition.dart';
import 'package:dry_devil/infrastructure/trusted_devices_composition.dart';
import 'package:dry_devil/infrastructure/trusted_identity_composition.dart';
import 'package:dry_devil/integrations/app_shutdown/app_shutdown_coordinator.dart';
import 'package:dry_devil/integrations/app_shutdown/i_app_shutdown_coordinator.dart';
import 'package:dry_devil/integrations/bettercap/bettercap_api_client_factory.dart';
import 'package:dry_devil/integrations/bettercap/bettercap_caplet_store.dart';
import 'package:dry_devil/integrations/bettercap/bettercap_event_channel.dart';
import 'package:dry_devil/integrations/bettercap/bettercap_event_exporter.dart';
import 'package:dry_devil/integrations/bettercap/bettercap_network_interfaces_source.dart';
import 'package:dry_devil/integrations/bettercap/bettercap_port_allocator.dart';
import 'package:dry_devil/integrations/device/directory_device_identity.dart';
import 'package:dry_devil/integrations/dos_tools/dos_tool_probe.dart';
import 'package:dry_devil/integrations/hashcat/directory_hashcat_files.dart';
import 'package:dry_devil/integrations/hashcat/headless_hashcat_resources.dart';
import 'package:dry_devil/integrations/hcx_output/directory_hcx_capture_files.dart';
import 'package:dry_devil/integrations/nmap_output/nmap_xml_output.dart';
import 'package:dry_devil/integrations/process/i_process_runner.dart';
import 'package:dry_devil/integrations/sharing/directory_sharing_files.dart';
import 'package:dry_devil/integrations/storage/hive_bettercap_store.dart';
import 'package:dry_devil/integrations/storage/hive_dos_history_store.dart';
import 'package:dry_devil/integrations/storage/hive_handshake_history_store.dart';
import 'package:dry_devil/integrations/storage/hive_hashcat_job_store.dart';
import 'package:dry_devil/integrations/storage/hive_nmap_history_store.dart';
import 'package:dry_devil/integrations/storage/hive_trusted_devices_store.dart';
import 'package:dry_devil/integrations/system_info_source/system_info_source.dart';
import 'package:dry_devil/integrations/wireless/i_monitor_mode_manager.dart';
import 'package:dry_devil/integrations/wireless/monitor_mode_manager.dart';
import 'package:dry_devil/modules/bettercap/repositories/bettercap_engine/bettercap_engine_repository.dart';
import 'package:dry_devil/modules/bettercap/repositories/bettercap_history/bettercap_history_repository.dart';
import 'package:dry_devil/modules/bettercap/repositories/bettercap_history/bettercap_run_recorder.dart';
import 'package:dry_devil/modules/bettercap/repositories/bettercap_settings/bettercap_settings_repository.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_engine/bettercap_engine_service.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_history/bettercap_history_service.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_plan/bettercap_plan_service.dart';
import 'package:dry_devil/modules/control_api/services/operations/dos/dos_capabilities_operation.dart';
import 'package:dry_devil/modules/control_api/services/operations/dos/dos_history_operation.dart';
import 'package:dry_devil/modules/control_api/services/operations/dos/dos_start_operation.dart';
import 'package:dry_devil/modules/control_api/services/operations/dos/dos_stop_operation.dart';
import 'package:dry_devil/modules/control_api/services/operations/field_data_port_operation.dart';
import 'package:dry_devil/modules/control_api/services/operations/i_operation_registry.dart';
import 'package:dry_devil/modules/control_api/services/operations/nmap_scan_operation.dart';
import 'package:dry_devil/modules/control_api/services/operations/operation_registry.dart';
import 'package:dry_devil/modules/control_api/services/operations/system_ping_operation.dart';
import 'package:dry_devil/modules/control_api/services/operations/trusted_devices/trusted_devices_operations.dart';
import 'package:dry_devil/modules/control_api/services/operations/wifi/wifi_connect_operation.dart';
import 'package:dry_devil/modules/control_api/services/operations/wifi/wifi_disconnect_operation.dart';
import 'package:dry_devil/modules/control_api/services/operations/wifi/wifi_forget_operation.dart';
import 'package:dry_devil/modules/control_api/services/operations/wifi/wifi_scan_operation.dart';
import 'package:dry_devil/modules/control_api/services/operations/wifi/wifi_status_operation.dart';
import 'package:dry_devil/modules/dos/repositories/dos/dos_repository.dart';
import 'package:dry_devil/modules/dos/repositories/dos_history/dos_history_repository.dart';
import 'package:dry_devil/modules/dos/services/catalog/dos_technique_catalog.dart';
import 'package:dry_devil/modules/dos/services/dos_service.dart';
import 'package:dry_devil/modules/dos/services/supervisor/dos_process_supervisor.dart';
import 'package:dry_devil/modules/field_control/repositories/field_control/field_control_repository.dart';
import 'package:dry_devil/modules/field_control/services/field_control/field_control_service.dart';
import 'package:dry_devil/modules/handshake/domain/usecases/network_activity/load_network_activity_use_case.dart';
import 'package:dry_devil/modules/handshake/repositories/handshake/handshake_repository.dart';
import 'package:dry_devil/modules/handshake/repositories/handshake_history/handshake_history_repository.dart';
import 'package:dry_devil/modules/handshake/services/handshake/handshake_service.dart';
import 'package:dry_devil/modules/handshake/services/handshake_history/handshake_history_service.dart';
import 'package:dry_devil/modules/handshake/services/parser/handshake_parser.dart';
import 'package:dry_devil/modules/hashcat/repositories/hashcat/hashcat_repository.dart';
import 'package:dry_devil/modules/hashcat/services/hashcat/hashcat_service.dart';
import 'package:dry_devil/modules/home/repositories/system_info/system_info_repository.dart';
import 'package:dry_devil/modules/home/services/system_info/system_info_service.dart';
import 'package:dry_devil/modules/nmap/repositories/nmap/nmap_repository.dart';
import 'package:dry_devil/modules/nmap/repositories/nmap_history/nmap_history_repository.dart';
import 'package:dry_devil/modules/nmap/services/command_builder/nmap_command_builder.dart';
import 'package:dry_devil/modules/nmap/services/nmap/nmap_service.dart';
import 'package:dry_devil/modules/nmap/services/nmap_history/nmap_history_service.dart';
import 'package:dry_devil/modules/nmap/services/nmap_run/nmap_run_service.dart';
import 'package:dry_devil/modules/nmap/services/report_parser/nmap_report_parser.dart';
import 'package:dry_devil/modules/remote_ui/screens/bettercap_ui_screen.dart';
import 'package:dry_devil/modules/remote_ui/screens/dos_ui_screen.dart';
import 'package:dry_devil/modules/remote_ui/screens/handshake_ui_screen.dart';
import 'package:dry_devil/modules/remote_ui/screens/history_ui_screen.dart';
import 'package:dry_devil/modules/remote_ui/screens/nmap_ui_screen.dart';
import 'package:dry_devil/modules/remote_ui/screens/settings_ui_screen.dart';
import 'package:dry_devil/modules/remote_ui/screens/sharing_ui_screen.dart';
import 'package:dry_devil/modules/remote_ui/screens/trusted_devices_ui_screen.dart';
import 'package:dry_devil/modules/remote_ui/screens/wifi_ui_screen.dart';
import 'package:dry_devil/modules/remote_ui/services/i_remote_ui_service.dart';
import 'package:dry_devil/modules/trusted_devices/domain/usecases/apply_trust_provisioning/apply_trust_provisioning_use_case.dart';
import 'package:dry_devil/modules/trusted_devices/domain/usecases/trusted_devices_client/trusted_devices_client.dart';
import 'package:dry_devil/modules/trusted_devices/repositories/trusted_devices/trusted_devices_repository.dart';
import 'package:dry_devil/modules/trusted_devices/services/trust_http/trust_http_api.dart';
import 'package:dry_devil/modules/remote_ui/services/remote_ui_service.dart';
import 'package:dry_devil/modules/remote_ui/services/ui_screen_registry.dart';
import 'package:dry_devil/modules/sharing/services/artifacts/i_artifact_transfer_service.dart';
import 'package:dry_devil/modules/wifi_client/domain/usecases/connect_wifi_network/connect_wifi_network_use_case.dart';
import 'package:dry_devil/modules/wifi_client/domain/usecases/connect_wifi_network/i_connect_wifi_network_use_case.dart';
import 'package:dry_devil/modules/wifi_client/domain/usecases/disconnect_wifi/disconnect_wifi_use_case.dart';
import 'package:dry_devil/modules/wifi_client/domain/usecases/disconnect_wifi/i_disconnect_wifi_use_case.dart';
import 'package:dry_devil/modules/wifi_client/domain/usecases/forget_wifi_network/forget_wifi_network_use_case.dart';
import 'package:dry_devil/modules/wifi_client/domain/usecases/forget_wifi_network/i_forget_wifi_network_use_case.dart';
import 'package:dry_devil/modules/wifi_client/domain/usecases/load_wifi_status/i_load_wifi_status_use_case.dart';
import 'package:dry_devil/modules/wifi_client/domain/usecases/load_wifi_status/load_wifi_status_use_case.dart';
import 'package:dry_devil/modules/wifi_client/domain/usecases/read_wifi_profile_secret/i_read_wifi_profile_secret_use_case.dart';
import 'package:dry_devil/modules/wifi_client/domain/usecases/read_wifi_profile_secret/read_wifi_profile_secret_use_case.dart';
import 'package:dry_devil/modules/wifi_client/domain/usecases/scan_wifi_networks/i_scan_wifi_networks_use_case.dart';
import 'package:dry_devil/modules/wifi_client/domain/usecases/scan_wifi_networks/scan_wifi_networks_use_case.dart';
import 'package:dry_devil/modules/wifi_client/repositories/wifi_client/wifi_client_repository.dart';
import 'package:dry_devil/modules/wifi_client/services/wifi_client/wifi_client_service.dart';

/// Casos de uso del cliente WiFi, compartidos por la app y el daemon.
final class WifiClientUseCases {
  const WifiClientUseCases({
    required this.scanNetworks,
    required this.loadStatus,
    required this.readProfileSecret,
    required this.connect,
    required this.disconnect,
    required this.forget,
  });

  final IScanWifiNetworksUseCase scanNetworks;
  final ILoadWifiStatusUseCase loadStatus;
  final IReadWifiProfileSecretUseCase readProfileSecret;
  final IConnectWifiNetworkUseCase connect;
  final IDisconnectWifiUseCase disconnect;
  final IForgetWifiNetworkUseCase forget;
}

/// Dependencias de UI remota y operaciones que ambos composition roots usan.
final class RemoteUiBundle {
  const RemoteUiBundle({
    required this.operations,
    required this.remoteUi,
    required this.shutdown,
    required this.artifacts,
    required this.wifiClient,
    required this.trustedDevicesClient,
    required this.trustedIdentity,
    this.trustedDevices,
  });

  final IOperationRegistry operations;
  final IRemoteUiService remoteUi;
  final IAppShutdownCoordinator shutdown;
  final IArtifactTransferService artifacts;
  final WifiClientUseCases wifiClient;

  /// Cliente local de confianza compartido por catálogo y SDUI.
  final TrustedDevicesClient trustedDevicesClient;
  final TrustedIdentityBundle trustedIdentity;

  /// Grafo de "Dispositivos de confianza"; el servidor no se arranca acá.
  final TrustedDevicesBundle? trustedDevices;
}

/// Construye el bundle puro (sin Flutter ni cubits).
RemoteUiBundle buildRemoteUiBundle({
  required IProcessRunner processRunner,
  required String dataDir,
  IAppLogger logger = const NoopAppLogger(),
  IAppShutdownCoordinator? shutdownCoordinator,
}) {
  final shutdown = shutdownCoordinator ?? AppShutdownCoordinator();

  // Nmap
  final nmapHistoryService = NmapHistoryService(
    repository: NmapHistoryRepository(
      store: const HiveNmapHistoryStore(),
      logger: logger,
    ),
  );
  final nmapRunService = NmapRunService(
    service: NmapService(
      repository: NmapRepository(
        processRunner: processRunner,
        xmlOutputFactory: const NmapXmlOutputFactory(),
        logger: logger,
      ),
    ),
    reportParser: const NmapReportParser(),
    historyService: nmapHistoryService,
  );
  const nmapCommandBuilder = NmapCommandBuilder();

  // Handshake
  final handshakeHistoryRepository = HandshakeHistoryRepository(
    store: const HiveHandshakeHistoryStore(),
    logger: logger,
  );
  final handshakeHistoryService = HandshakeHistoryService(
    repository: handshakeHistoryRepository,
  );
  const handshakeParser = HandshakeParser();
  final hcxCaptureFiles = DirectoryHcxCaptureFiles(
    rootPath: '$dataDir/dry_devil/handshakes',
  );
  final handshakeService = HandshakeService(
    repository: HandshakeRepository(
      processRunner: processRunner,
      captureFiles: hcxCaptureFiles,
      parser: handshakeParser,
      logger: logger,
    ),
  );

  // Hashcat (headless: sin assets de Flutter)
  final hashcatFiles = DirectoryHashcatFiles(
    rootPath: '$dataDir/dry_devil/hashcat',
  );
  final hashcatRepository = HashcatRepository(
    processRunner: processRunner,
    files: hashcatFiles,
    resources: HeadlessHashcatResources(files: hashcatFiles),
    jobStore: const HiveHashcatJobStore(),
    logger: logger,
  );
  final systemInfoService = SystemInfoService(
    repository: SystemInfoRepository(
      source: SystemInfoSource(processRunner: processRunner),
      logger: logger,
    ),
  );
  final hashcatService = HashcatService(
    repository: hashcatRepository,
    systemInfo: systemInfoService,
  );

  // Actividad de red: mismas entradas que la UI local (historial + hashcat).
  // La pantalla SDUI todavía no la consume; queda reservada para la deuda P22.
  final networkActivityUseCase = LoadNetworkActivityUseCase(
    history: handshakeHistoryRepository,
    hashcatRepository: hashcatRepository,
  );

  // Sharing
  final sharingGraph = buildSharingGraph(
    files: DirectorySharingFiles(rootPath: '$dataDir/dry_devil/sharing'),
    identity: DirectoryDeviceIdentity(rootPath: '$dataDir/dry_devil'),
    hcx: hcxCaptureFiles,
    hashcatFiles: hashcatFiles,
    handshakes: handshakeHistoryRepository,
    hashcat: hashcatRepository,
    logger: logger,
  );

  // Identidad de confianza Ed25519: misma raíz de datos que Hive.
  final trustedIdentity = buildTrustedIdentityBundleForRoot(
    rootPath: '$dataDir/dry_devil',
  );

  // Bettercap
  const bettercapStore = HiveBettercapStore();
  const bettercapApiClientFactory = BettercapApiClientFactory();
  final bettercapCapletStore = BettercapCapletStore();
  final bettercapPortAllocator = BettercapPortAllocator();
  final bettercapInterfacesSource = BettercapNetworkInterfacesSource(
    processRunner: processRunner,
  );
  final bettercapEventExporter = BettercapEventExporter();
  final bettercapHistoryRepository = BettercapHistoryRepository(
    store: bettercapStore,
    logger: logger,
  );
  final bettercapRunRecorder = BettercapRunRecorder(
    repository: bettercapHistoryRepository,
    logger: logger,
  );
  final bettercapSettingsRepository = BettercapSettingsRepository(
    store: bettercapStore,
    logger: logger,
  );
  final bettercapEngineRepository = BettercapEngineRepository(
    processRunner: processRunner,
    apiClientFactory: bettercapApiClientFactory,
    eventChannelFactory: BettercapEventChannel.new,
    capletStore: bettercapCapletStore,
    portAllocator: bettercapPortAllocator,
    interfacesSource: bettercapInterfacesSource,
    shutdownCoordinator: shutdown,
    eventExporter: bettercapEventExporter,
    runRecorder: bettercapRunRecorder,
  );
  final bettercapEngineService = BettercapEngineService(
    repository: bettercapEngineRepository,
    interfacesSource: bettercapInterfacesSource,
  );
  final bettercapPlanService = BettercapPlanService(
    engineRepository: bettercapEngineRepository,
    settingsRepository: bettercapSettingsRepository,
  );
  final bettercapHistoryService = BettercapHistoryService(
    repository: bettercapHistoryRepository,
  );

  // DoS
  const dosTechniqueCatalog = DosTechniqueCatalog();
  final dosRepository = DosRepository(
    probe: DosToolProbe(processRunner: processRunner, logger: logger),
    processRunner: processRunner,
    logger: logger,
  );
  final dosSupervisor = DosProcessSupervisor(
    repository: dosRepository,
    logger: logger,
  );
  shutdown.register(dosSupervisor.dispose);
  final monitorModeManager = MonitorModeManager(processRunner: processRunner);
  final dosService = DosService(
    repository: dosRepository,
    historyRepository: DosHistoryRepository(
      store: const HiveDosHistoryStore(),
      logger: logger,
    ),
    catalog: dosTechniqueCatalog,
    supervisor: dosSupervisor,
    monitorModeManager: monitorModeManager,
    logger: logger,
  );

  // A wireless DoS that crashed left the adapter in monitor mode and
  // NetworkManager stopped; undo it once at startup with the same store the
  // service uses. Best-effort and non-blocking: it is skipped while a session
  // is already running and never delays building the server.
  _recoverStaleMonitorLease(monitorModeManager, dosSupervisor, logger);

  // Cliente WiFi: NetworkManager conserva los perfiles; Dry Devil no persiste
  // la contraseña ni una copia de la conexión.
  final wifiClientRepository = WifiClientRepository(
    processRunner: processRunner,
  );
  final wifiClientService = WifiClientService(repository: wifiClientRepository);
  final readWifiProfileSecret = ReadWifiProfileSecretUseCase(
    service: wifiClientService,
  );
  final wifiClient = WifiClientUseCases(
    scanNetworks: ScanWifiNetworksUseCase(service: wifiClientService),
    loadStatus: LoadWifiStatusUseCase(service: wifiClientService),
    readProfileSecret: readWifiProfileSecret,
    connect: ConnectWifiNetworkUseCase(
      service: wifiClientService,
      monitorModeManager: monitorModeManager,
    ),
    disconnect: DisconnectWifiUseCase(service: wifiClientService),
    forget: ForgetWifiNetworkUseCase(service: wifiClientService),
  );

  // Dispositivos de confianza: mismo grafo y raíz que la identidad. Construir
  // el bundle no abre el socket; el daemon decide cuándo llamar a `start()`.
  final trustRepository = TrustedDevicesRepository(
    store: const HiveTrustedDevicesStore(),
    logger: logger,
  );
  final provisioningApplier = ApplyTrustProvisioningUseCase(
    connectWifi: wifiClient.connect,
    devices: trustRepository,
  );
  final trustedDevices = buildTrustedDevicesBundle(
    identity: trustedIdentity.service,
    crypto: trustedIdentity.crypto,
    store: const HiveTrustedDevicesStore(),
    repository: trustRepository,
    provisioningApplier: provisioningApplier,
    rootPath: '$dataDir/dry_devil',
    port: 8768,
    logger: logger,
  );
  final trustedDevicesClient = TrustedDevicesClient(
    api: TrustHttpApi(logger: logger),
    longRunningApi: TrustHttpApi(
      timeout: const Duration(seconds: 30),
      logger: logger,
    ),
    adminTokens: trustedDevices.adminTokens,
    baseUri: Uri.parse('http://127.0.0.1:8768'),
    logger: logger,
  );

  // Campo
  final fieldControlRepository = FieldControlRepository(
    processRunner: processRunner,
  );
  final fieldControlService = FieldControlService(
    repository: fieldControlRepository,
  );

  // Pantallas y registro de operaciones.
  final remoteUi = RemoteUiService(
    registry: UiScreenRegistry.remoteUi(
      nmap: NmapUiScreen(
        builder: nmapCommandBuilder,
        runService: nmapRunService,
      ),
      history: HistoryUiScreen(
        nmapHistory: nmapHistoryService,
        handshakeHistory: handshakeHistoryService,
      ),
      handshake: HandshakeUiScreen(
        service: handshakeService,
        parser: handshakeParser,
        history: handshakeHistoryService,
        networkActivity: networkActivityUseCase,
      ),
      bettercap: BettercapUiScreen(
        engine: bettercapEngineService,
        plan: bettercapPlanService,
        history: bettercapHistoryService,
      ),
      dos: DosUiScreen(service: dosService, catalog: dosTechniqueCatalog),
      settings: SettingsUiScreen(service: fieldControlService),
      sharing: SharingUiScreen(
        exportBundle: sharingGraph.exportBundle,
        importBundle: sharingGraph.importBundle,
        listIncoming: sharingGraph.listIncoming,
        listBundles: sharingGraph.listBundles,
        listResults: sharingGraph.listResults,
        addPeer: sharingGraph.addPeer,
        listPeers: sharingGraph.listPeers,
        removePeer: sharingGraph.removePeer,
        pingPeer: sharingGraph.pingPeer,
        sendBundle: sharingGraph.sendBundle,
        listRemoteBundles: sharingGraph.listRemoteBundles,
        fetchBundle: sharingGraph.fetchBundle,
        handshakes: handshakeHistoryService,
        hashcat: hashcatService,
      ),
      wifi: WifiUiScreen(
        scanNetworks: wifiClient.scanNetworks,
        loadStatus: wifiClient.loadStatus,
        connect: wifiClient.connect,
        disconnect: wifiClient.disconnect,
        forget: wifiClient.forget,
      ),
      trustedDevices: TrustedDevicesUiScreen(
        client: trustedDevicesClient,
        loadStatus: wifiClient.loadStatus,
        readProfileSecret: wifiClient.readProfileSecret,
      ),
    ),
  );

  final operations = OperationRegistry([
    NmapScanOperation(
      runService: nmapRunService,
      commandBuilder: nmapCommandBuilder,
    ),
    SystemPingOperation(processRunner),
    FieldDataPortOperation(fieldControlService),
    WifiScanOperation(wifiClient.scanNetworks),
    WifiStatusOperation(wifiClient.loadStatus),
    WifiConnectOperation(wifiClient.connect),
    WifiDisconnectOperation(wifiClient.disconnect),
    WifiForgetOperation(wifiClient.forget),
    DosCapabilitiesOperation(dosService, dosTechniqueCatalog),
    DosStartOperation(dosService, dosTechniqueCatalog),
    DosStopOperation(dosService),
    DosHistoryOperation(dosService),
    ...sharingGraph.operations,
    ...trustedDevicesOperations(trustedDevicesClient),
  ]);

  return RemoteUiBundle(
    operations: operations,
    remoteUi: remoteUi,
    shutdown: shutdown,
    artifacts: sharingGraph.artifacts,
    wifiClient: wifiClient,
    trustedDevicesClient: trustedDevicesClient,
    trustedIdentity: trustedIdentity,
    trustedDevices: trustedDevices,
  );
}

/// Restores a monitor lease left by a crashed wireless run.
///
/// Runs after the bundle is wired and is deliberately not awaited: the daemon
/// must start even when `systemctl start NetworkManager` is slow or fails. It
/// is skipped while a DoS session is already active so a live run is never
/// torn down.
void _recoverStaleMonitorLease(
  IMonitorModeManager monitorModeManager,
  DosProcessSupervisor supervisor,
  IAppLogger logger,
) {
  if (supervisor.activeSession != null) return;
  unawaited(() async {
    if (supervisor.activeSession != null) return;
    try {
      final result = await monitorModeManager.recoverStaleLease();
      if (result case Failure(:final error)) {
        logger.warning(
          'dos.monitor_recover_failed',
          'No se pudo restaurar el modo monitor de una corrida anterior.',
          data: <String, Object?>{'errorCode': error.code},
        );
      }
    } on Object catch (error) {
      logger.warning(
        'dos.monitor_recover_failed',
        'No se pudo restaurar el modo monitor de una corrida anterior.',
        data: <String, Object?>{'details': '$error'},
      );
    }
  }());
}
