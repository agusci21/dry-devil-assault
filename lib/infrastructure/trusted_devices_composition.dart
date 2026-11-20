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
import 'package:dry_devil/modules/trusted_devices/repositories/trusted_devices/i_trusted_devices_repository.dart';
import 'package:dry_devil/modules/trusted_devices/repositories/trusted_devices/trusted_devices_repository.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_registry/i_pairing_registry.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_registry/pairing_registry.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_transport/http_pairing_transport.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_transport/i_pairing_transport.dart';
import 'package:dry_devil/modules/trusted_devices/services/trust_admin_token/trust_admin_token_store.dart';
import 'package:dry_devil/modules/trusted_devices/services/trust_event_bus/trust_event_bus.dart';
import 'package:dry_devil/modules/trusted_devices/services/trust_http/trust_http_api.dart';
import 'package:dry_devil/modules/trusted_devices/services/trust_http/trust_http_server.dart';
import 'package:dry_devil/modules/trusted_devices/services/trust_peer_client/http_trust_peer_client.dart';
import 'package:dry_devil/modules/trusted_devices/services/trust_peer_client/i_trust_peer_client.dart';
import 'package:dry_devil/modules/trusted_devices/services/trusted_devices_engine/trusted_devices_engine.dart';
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

  /// Raíz donde vive el token de administración (`trust_admin_token`).
  final String rootPath;

  /// Crea el token (si falta) y abre el servidor HTTP.
  Future<Result<int>> start() => server.start();

  /// Cierra el servidor HTTP.
  Future<void> stop() => server.stop();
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
}) {
  final api = TrustHttpApi(logger: logger);
  final peerClient = HttpTrustPeerClient(api: api);
  final pairingTransport = HttpPairingTransport(api: api);
  final events = TrustEventBus(now: now);
  final nonces = NonceStore(now: now);
  final repository = TrustedDevicesRepository(store: store, logger: logger);
  final registry = PairingRegistry(
    identity: identity,
    crypto: crypto,
    nonces: nonces,
    transport: pairingTransport,
    now: now,
  );
  final engine = TrustedDevicesEngine(
    registry: registry,
    repository: repository,
    identity: identity,
    crypto: crypto,
    nonces: nonces,
    peerClient: peerClient,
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
    port: port,
    logger: logger,
  );

  return TrustedDevicesBundle(
    engine: engine,
    registry: registry,
    repository: repository,
    events: events,
    adminTokens: adminTokens,
    server: server,
    pairingTransport: pairingTransport,
    peerClient: peerClient,
    rootPath: rootPath,
  );
}
