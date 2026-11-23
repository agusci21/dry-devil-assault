// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Composition root compartido de "Dispositivos de confianza".
//
// Arma el grafo completo (servidor HTTP, engine, registro de pareo,
// repositorio, bus de eventos y clientes) sin `package:flutter`: lo pueden usar
// tanto la app de escritorio como el daemon headless. No registra nada en DI y
// no arranca el servidor: eso queda en `ioc_manager.dart`,
// `remote_ui_composition.dart` y en `bundle.start()`.
import 'package:dry_devil/core/logging/i_app_logger.dart';
import 'package:dry_devil/core/logging/noop_app_logger.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/integrations/crypto/i_crypto_engine.dart';
import 'package:dry_devil/integrations/storage/i_trusted_devices_store.dart';
import 'package:dry_devil/modules/trusted_devices/integrations/bt/bt_adapter.dart';
import 'package:dry_devil/modules/trusted_devices/integrations/bt/bt_trust_bridge.dart';
import 'package:dry_devil/modules/trusted_devices/integrations/bt/bt_trust_channel.dart';
import 'package:dry_devil/modules/trusted_devices/repositories/trusted_devices/i_trusted_devices_repository.dart';
import 'package:dry_devil/modules/trusted_devices/repositories/trusted_devices/trusted_devices_repository.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_registry/i_pairing_registry.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_registry/pairing_registry.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_transport/bt_pairing_transport.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_transport/http_pairing_transport.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_transport/i_pairing_transport.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_transport/pairing_transport_router.dart';
import 'package:dry_devil/modules/trusted_devices/services/trust_admin_token/trust_admin_token_store.dart';
import 'package:dry_devil/modules/trusted_devices/services/trust_event_bus/trust_event_bus.dart';
import 'package:dry_devil/modules/trusted_devices/services/trust_http/trust_http_api.dart';
import 'package:dry_devil/modules/trusted_devices/services/trust_http/trust_http_server.dart';
import 'package:dry_devil/modules/trusted_devices/services/trust_peer_client/bt_trust_peer_client.dart';
import 'package:dry_devil/modules/trusted_devices/services/trust_peer_client/http_trust_peer_client.dart';
import 'package:dry_devil/modules/trusted_devices/services/trust_peer_client/i_trust_peer_client.dart';
import 'package:dry_devil/modules/trusted_devices/services/trust_peer_client/trust_peer_client_router.dart';
import 'package:dry_devil/modules/trusted_devices/services/trust_provisioning/bt_provisioning_peer_client.dart';
import 'package:dry_devil/modules/trusted_devices/services/trust_provisioning/http_provisioning_peer_client.dart';
import 'package:dry_devil/modules/trusted_devices/services/trust_provisioning/i_trust_provisioning_service.dart';
import 'package:dry_devil/modules/trusted_devices/services/trust_provisioning/provisioning_peer_client_router.dart';
import 'package:dry_devil/modules/trusted_devices/services/trust_provisioning/trust_provisioning_service.dart';
import 'package:dry_devil/modules/trusted_devices/services/trusted_devices_engine/trusted_devices_engine.dart';
import 'package:dry_devil/modules/trusted_devices/domain/usecases/apply_trust_provisioning/i_apply_trust_provisioning_use_case.dart';
import 'package:dry_devil/modules/trusted_devices/services/trusted_identity/i_trusted_identity_service.dart';
import 'package:dry_devil/modules/trusted_devices/services/trusted_nonce/nonce_store.dart';

/// Grafo de "Dispositivos de confianza" listo para un composition root.
///
/// Expone las piezas compartidas por la UI, el catálogo y la TUI, y el servidor
/// HTTP que atiende a los pares. Construirlo no abre sockets: el llamador
/// decide cuándo con [start] y cuándo cerrar con [stop].
final class TrustedDevicesBundle {
  const TrustedDevicesBundle({
    required this.engine,
    required this.registry,
    required this.repository,
    required this.events,
    required this.adminTokens,
    required this.server,
    required this.pairingTransport,
    required this.peerClient,
    required this.provisioning,
    required this.btBridge,
    required this.btAdapter,
    required this.rootPath,
  });

  final TrustedDevicesEngine engine;
  final IPairingRegistry registry;
  final ITrustedDevicesRepository repository;
  final TrustEventBus events;
  final TrustAdminTokenStore adminTokens;
  final TrustHttpServer server;
  final IPairingTransport pairingTransport;
  final ITrustPeerClient peerClient;

  /// Aprovisionamiento cifrado de WiFi/BT sobre el mismo canal de confianza.
  final ITrustProvisioningService provisioning;

  /// Puente RFCOMM que reenvía las conexiones Bluetooth al servidor local.
  final BtTrustBridge btBridge;

  /// Estado/preparación del adaptador Bluetooth local.
  final IBtAdapter btAdapter;

  /// Raíz donde vive el token de administración (`trust_admin_token`).
  final String rootPath;

  /// Crea el token (si falta), abre el servidor HTTP y, si se puede, el puente
  /// Bluetooth hacia ese puerto.
  ///
  /// El puente es best-effort: si falta `python3` o el bind RFCOMM no está
  /// disponible, se loguea y el servidor HTTP sigue siendo el resultado.
  Future<Result<int>> start() async {
    final started = await server.start();
    if (started is! Success<int>) return started;

    final port = started.value;
    try {
      await btBridge.start(targetPort: port);
    } on Object {
      // El puente nunca lanza: el servidor ya quedó arriba.
    }
    return Success(port);
  }

  /// Detiene el puente Bluetooth y después el servidor HTTP.
  Future<void> stop() async {
    await btBridge.stop();
    await server.stop();
  }
}

/// Construye el grafo sobre las integraciones recibidas.
///
/// No toca el disco ni abre sockets. [now] se inyecta en el bus, el almacén de
/// nonces, el registro y el engine para que los tiempos sean consistentes.
TrustedDevicesBundle buildTrustedDevicesBundle({
  required ITrustedIdentityService identity,
  required ICryptoEngine crypto,
  required ITrustedDevicesStore store,
  required String rootPath,
  int port = 8768,
  IAppLogger logger = const NoopAppLogger(),
  DateTime Function()? now,
  ITrustedDevicesRepository? repository,
  IApplyTrustProvisioningUseCase? provisioningApplier,
}) {
  final api = TrustHttpApi(logger: logger);
  final btAdapter = BtAdapter(logger: logger);
  final btBridge = BtTrustBridge(
    rootPath: rootPath,
    adapter: btAdapter,
    logger: logger,
  );
  // Cada endpoint del engine debe fallar rápido; las operaciones de pareo
  // conservan el timeout normal del API.
  final peerApi = TrustHttpApi(
    timeout: const Duration(seconds: 3),
    logger: logger,
  );
  final btPeerChannel = BtTrustChannel(
    clientScriptPath: btBridge.clientScriptPath,
    timeout: const Duration(seconds: 4),
    adapter: btAdapter,
    powerOnAdapter: false,
    logger: logger,
  );
  final btPairingChannel = BtTrustChannel(
    clientScriptPath: btBridge.clientScriptPath,
    timeout: const Duration(seconds: 15),
    adapter: btAdapter,
    logger: logger,
  );
  final pairingTransport = PairingTransportRouter(
    http: HttpPairingTransport(api: api),
    bt: BtPairingTransport(channel: btPairingChannel),
  );
  final peerClient = TrustPeerClientRouter(
    http: HttpTrustPeerClient(api: peerApi),
    bt: BtTrustPeerClient(channel: btPeerChannel),
  );
  final provisioningPeerClient = ProvisioningPeerClientRouter(
    http: HttpProvisioningPeerClient(api: api),
    bt: BtProvisioningPeerClient(channel: btPairingChannel),
  );
  final events = TrustEventBus(now: now);
  final nonces = NonceStore(now: now);
  final devices =
      repository ?? TrustedDevicesRepository(store: store, logger: logger);
  final registry = PairingRegistry(
    identity: identity,
    crypto: crypto,
    nonces: nonces,
    transport: pairingTransport,
    now: now,
  );
  final engine = TrustedDevicesEngine(
    registry: registry,
    repository: devices,
    identity: identity,
    crypto: crypto,
    nonces: nonces,
    peerClient: peerClient,
    events: events,
    now: now,
    logger: logger,
  );
  final provisioning = TrustProvisioningService(
    devices: devices,
    identity: identity,
    crypto: crypto,
    nonces: nonces,
    peerClient: provisioningPeerClient,
    events: events,
    now: now,
    logger: logger,
  );
  final adminTokens = TrustAdminTokenStore(
    rootPath: rootPath,
    crypto: crypto,
    logger: logger,
  );
  final server = TrustHttpServer(
    engine: engine,
    adminTokens: adminTokens,
    provisioning: provisioning,
    provisioningApplier: provisioningApplier,
    port: port,
    logger: logger,
    bluetoothAdapter: btAdapter,
    ensureBluetoothBridge: () async {
      final result = await btBridge.start(targetPort: port);
      return result is Success<bool> && result.value;
    },
    bluetoothBridgeRunning: () => btBridge.isRunning,
  );

  return TrustedDevicesBundle(
    engine: engine,
    registry: registry,
    repository: devices,
    events: events,
    adminTokens: adminTokens,
    server: server,
    pairingTransport: pairingTransport,
    peerClient: peerClient,
    provisioning: provisioning,
    btBridge: btBridge,
    btAdapter: btAdapter,
    rootPath: rootPath,
  );
}
