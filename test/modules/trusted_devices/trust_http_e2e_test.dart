// SPDX-License-Identifier: AGPL-3.0-or-later
//
// End-to-end del flujo real de "Dispositivos de confianza" sobre HTTP.
//
// Levanta dos `TrustedDevicesBundle` reales (servidor HTTP incluido) con
// `port: 0`, identidades Ed25519 distintas y almacenes en memoria, y opera
// ambas puntas con el mismo `TrustedDevicesClient` que usan la UI y SDUI.
// No hay red externa, Hive ni procesos externos: los tokens de administración
// se escriben antes de `start()` para que `ensure()` solo los lea.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/infrastructure/trusted_devices_composition.dart';
import 'package:dry_devil/integrations/crypto/crypto_engine.dart';
import 'package:dry_devil/integrations/identity/i_identity_store.dart';
import 'package:dry_devil/integrations/storage/i_trusted_devices_store.dart';
import 'package:dry_devil/modules/trusted_devices/domain/usecases/trusted_devices_client/trusted_devices_client.dart';
import 'package:dry_devil/modules/trusted_devices/entities/local_identity.dart';
import 'package:dry_devil/modules/trusted_devices/entities/pairing_session.dart';
import 'package:dry_devil/modules/trusted_devices/entities/trust_event.dart';
import 'package:dry_devil/modules/trusted_devices/integrations/mdns/i_mdns_publisher.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_protocol/pairing_domains.dart';
import 'package:dry_devil/modules/trusted_devices/services/trust_admin_token/trust_admin_token_store.dart';
import 'package:dry_devil/modules/trusted_devices/services/trust_http/trust_http_api.dart';
import 'package:dry_devil/modules/trusted_devices/services/trusted_identity/trusted_identity_service.dart';

const CryptoEngine _crypto = CryptoEngine();

final RegExp _sasPattern = RegExp(r'^\d{6}$');

T _ok<T>(Result<T> result) {
  expect(result, isA<Success<T>>(), reason: 'se esperaba Success, fue $result');
  return (result as Success<T>).value;
}

AppError _errorOf<T>(Result<T> result) {
  expect(result, isA<Failure<T>>(), reason: 'se esperaba Failure, fue $result');
  return (result as Failure<T>).error;
}

List<TrustEvent> _only(List<TrustEvent> events, TrustEventKind kind) => [
  for (final event in events)
    if (event.kind == kind) event,
];

void main() {
  late DateTime clock;
  late DateTime pairedAt;
  late Directory tempRoot;
  _Harness? harness;

  setUp(() async {
    clock = DateTime.utc(2026, 1, 1, 12);
    pairedAt = clock;
    tempRoot = await Directory.systemTemp.createTemp('trust_http_e2e_');
    harness = await _buildHarness(tempRoot, () => clock);
  });

  tearDown(() async {
    final current = harness;
    harness = null;
    if (current != null) {
      await current.laptop.bundle.stop();
      await current.pi.bundle.stop();
    }
    if (await tempRoot.exists()) await tempRoot.delete(recursive: true);
  });

  test('pareo, ping, eventos y desparejo completos por HTTP', () async {
    final h = harness!;
    final laptop = h.laptop;
    final pi = h.pi;

    // 1. Salud de ambos servidores reales.
    expect(_ok(await laptop.client.health()), isTrue);
    expect(_ok(await pi.client.health()), isTrue);

    // 2. Identidades distintas y con el nombre esperado.
    final laptopIdentity = _ok(await laptop.client.identity());
    final piIdentity = _ok(await pi.client.identity());
    expect(laptopIdentity.deviceId, laptop.local.deviceId);
    expect(piIdentity.deviceId, pi.local.deviceId);
    expect(laptopIdentity.deviceId, isNot(piIdentity.deviceId));
    expect(laptopIdentity.name, 'Portátil');
    expect(piIdentity.name, 'Raspberry Pi');

    // 3. El portátil inicia el pareo contra la Pi.
    final started = _ok(
      await laptop.client.start(
        transport: PairingTransport.http,
        host: '127.0.0.1',
        port: pi.bundle.server.port,
      ),
    );
    expect(started.phase, PairingPhase.awaitingLocalConfirm);
    expect(_sasPattern.hasMatch(started.sas), isTrue);
    expect(started.peerDeviceId, pi.local.deviceId);

    // 4. La Pi ve la sesión pendiente con el mismo SAS.
    final pending = _ok(await pi.client.pending());
    expect(pending, hasLength(1));
    final piSession = pending.single;
    expect(piSession.pairingId, started.pairingId);
    expect(piSession.sas, started.sas);
    expect(piSession.peerDeviceId, laptop.local.deviceId);

    // 5. La Pi (respondedor) confirma primero: espera al portátil.
    final piConfirmed = _ok(
      await pi.client.confirm(started.pairingId, sas: piSession.sas),
    );
    expect(piConfirmed.phase, PairingPhase.awaitingRemoteConfirm);
    final laptopStillPending = _ok(
      await laptop.client.status(started.pairingId),
    );
    expect(laptopStillPending.phase, PairingPhase.awaitingLocalConfirm);

    // 6. El portátil confirma y cierra el pareo en ambos lados.
    final laptopConfirmed = _ok(
      await laptop.client.confirm(started.pairingId, sas: started.sas),
    );
    expect(laptopConfirmed.phase, PairingPhase.confirmed);
    expect(_ok(await pi.client.pending()), isEmpty);

    final laptopDevices = _ok(await laptop.client.listDevices());
    expect(laptopDevices, hasLength(1));
    final piDevice = laptopDevices.single;
    expect(piDevice.deviceId, pi.local.deviceId);
    expect(piDevice.label, 'Raspberry Pi');
    expect(piDevice.publicKey, pi.local.publicKey);
    expect(piDevice.fingerprint, _crypto.sha256Hex(pi.local.publicKey));
    expect(piDevice.lastTransport, PairingTransport.http);
    expect(piDevice.pairedAt, pairedAt);
    expect(piDevice.lastSeenAt, pairedAt);
    expect(piDevice.endpoints, isNotEmpty);

    final piDevices = _ok(await pi.client.listDevices());
    expect(piDevices, hasLength(1));
    final laptopDevice = piDevices.single;
    expect(laptopDevice.deviceId, laptop.local.deviceId);
    expect(laptopDevice.label, 'Portátil');
    expect(laptopDevice.publicKey, laptop.local.publicKey);
    expect(laptopDevice.fingerprint, _crypto.sha256Hex(laptop.local.publicKey));
    expect(laptopDevice.lastTransport, PairingTransport.http);
    expect(laptopDevice.pairedAt, pairedAt);
    expect(laptopDevice.lastSeenAt, pairedAt);
    expect(laptopDevice.endpoints, isNotEmpty);

    // 7. Cada lado publica el `paired` del otro con su nombre visible.
    final laptopEvents = _ok(await laptop.client.events());
    final piEvents = _ok(await pi.client.events());
    expect(_only(laptopEvents, TrustEventKind.paired), hasLength(1));
    expect(
      _only(laptopEvents, TrustEventKind.paired).single.deviceName,
      'Raspberry Pi',
    );
    expect(_only(piEvents, TrustEventKind.paired), hasLength(1));
    expect(
      _only(piEvents, TrustEventKind.paired).single.deviceName,
      'Portátil',
    );

    // 8. Ping HTTP: ambos lados actualizan su último contacto.
    clock = clock.add(const Duration(minutes: 1));
    final ping = _ok(
      await laptop.client.ping(
        pi.local.deviceId,
        transport: PairingTransport.http,
      ),
    );
    expect(ping.pingId, isNotEmpty);
    expect(ping.latency, greaterThanOrEqualTo(Duration.zero));
    expect(ping.device.deviceId, pi.local.deviceId);
    expect(ping.device.lastSeenAt, clock);
    expect(ping.device.pairedAt, pairedAt);

    final laptopAfterPing = _ok(await laptop.client.listDevices()).single;
    expect(laptopAfterPing.lastSeenAt, clock);
    expect(laptopAfterPing.pairedAt, pairedAt);
    final piAfterPing = _ok(await pi.client.listDevices()).single;
    expect(piAfterPing.lastSeenAt, clock);
    expect(piAfterPing.pairedAt, pairedAt);

    final laptopPingEvents = _ok(await laptop.client.events());
    final piPingEvents = _ok(await pi.client.events());
    for (final kind in <TrustEventKind>[
      TrustEventKind.pingSent,
      TrustEventKind.pongReceived,
    ]) {
      final events = _only(laptopPingEvents, kind);
      expect(events, hasLength(1), reason: 'falta $kind en el portátil');
      expect(events.single.transport, PairingTransport.http);
    }
    for (final kind in <TrustEventKind>[
      TrustEventKind.pingReceived,
      TrustEventKind.pongSent,
    ]) {
      final events = _only(piPingEvents, kind);
      expect(events, hasLength(1), reason: 'falta $kind en la Pi');
      expect(events.single.transport, PairingTransport.http);
    }

    // 9. Desparejo: avisa al par, vacía ambas libretas y corta el ping.
    final unpair = _ok(await laptop.client.unpair(pi.local.deviceId));
    expect(unpair.peerNotified, isTrue);
    expect(_ok(await laptop.client.listDevices()), isEmpty);
    expect(_ok(await pi.client.listDevices()), isEmpty);
    expect(
      _only(_ok(await pi.client.events()), TrustEventKind.unpaired),
      hasLength(1),
    );

    final afterUnpair = await laptop.client.ping(
      pi.local.deviceId,
      transport: PairingTransport.http,
    );
    final blocked = _errorOf(afterUnpair);
    expect(
      blocked.code,
      anyOf('trusted_device_not_found', 'trusted_endpoint_missing'),
    );
  }, timeout: const Timeout(Duration(seconds: 30)));

  test('start contra un puerto cerrado falla sin persistir sesión', () async {
    final h = harness!;

    final probe = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final closedPort = probe.port;
    await probe.close();

    final result = await h.laptop.client.start(
      transport: PairingTransport.http,
      host: '127.0.0.1',
      port: closedPort,
    );
    final error = _errorOf(result);
    // El fallo de socket nace en el servidor local del portátil y vuelve
    // envuelto por la API admin; el código estable es el de transporte.
    expect(error.code, 'trust_http_unreachable');
    expect(_ok(await h.laptop.client.pending()), isEmpty);
    expect(_ok(await h.laptop.client.listDevices()), isEmpty);
  }, timeout: const Timeout(Duration(seconds: 30)));

  test(
    'status de un pairing_id inexistente devuelve pairing_not_found',
    () async {
      final h = harness!;

      final result = await h.laptop.client.status('no-existe');
      final error = _errorOf(result);
      expect(error.code, 'pairing_not_found');
    },
    timeout: const Timeout(Duration(seconds: 30)),
  );

  test('un token de otro directorio recibe trust_unauthorized', () async {
    final h = harness!;

    final rogue = TrustedDevicesClient(
      api: const TrustHttpApi(),
      adminTokens: TrustAdminTokenStore(
        rootPath: h.rogueRoot.path,
        crypto: _crypto,
      ),
      baseUri: h.laptop.baseUri,
    );

    final result = await rogue.identity();
    final error = _errorOf(result);
    expect(error.code, 'trust_unauthorized');
  }, timeout: const Timeout(Duration(seconds: 30)));
}

Future<_Harness> _buildHarness(
  Directory tempRoot,
  DateTime Function() now,
) async {
  final laptopRoot = await Directory(
    '${tempRoot.path}${Platform.pathSeparator}laptop',
  ).create();
  final piRoot = await Directory('${tempRoot.path}${Platform.pathSeparator}pi')
      .create();
  final rogueRoot = await Directory(
    '${tempRoot.path}${Platform.pathSeparator}rogue',
  ).create();

  // `ensure()` solo lee: el archivo ya existe con un token válido y distinto
  // por directorio, así se evita el `chmod` de la creación exclusiva.
  await _writeToken(laptopRoot, 'Laptop-token-${'A' * 32}');
  await _writeToken(piRoot, 'Pi-token-${'B' * 32}');
  await _writeToken(rogueRoot, 'Rogue-token-${'C' * 32}');

  final laptop = await _buildNode(name: 'Portátil', root: laptopRoot, now: now);
  final pi = await _buildNode(name: 'Raspberry Pi', root: piRoot, now: now);

  return _Harness(laptop: laptop, pi: pi, rogueRoot: rogueRoot);
}

Future<_Node> _buildNode({
  required String name,
  required Directory root,
  required DateTime Function() now,
}) async {
  final keys = await _crypto.generateKeyPair();
  final local = LocalIdentity(
    deviceId: _crypto.guidV4(),
    publicKey: keys.publicKey,
    privateKey: keys.privateKey,
    keyId: _crypto.sha256Hex(keys.publicKey),
    createdAt: DateTime.utc(2026),
    name: name,
  );
  final identity = TrustedIdentityService(
    store: _FakeIdentityStore(existing: local),
    crypto: _crypto,
    name: name,
  );
  final bundle = buildTrustedDevicesBundle(
    identity: identity,
    crypto: _crypto,
    store: _FakeTrustedDevicesStore(),
    rootPath: root.path,
    port: 0,
    now: now,
    mdnsPublisher: const NoopMdnsPublisher(),
  );
  expect(_ok(await bundle.start()), greaterThan(0));
  final baseUri = Uri.parse('http://127.0.0.1:${bundle.server.port}');
  final client = TrustedDevicesClient(
    api: const TrustHttpApi(),
    adminTokens: bundle.adminTokens,
    baseUri: baseUri,
  );
  return _Node(local: local, bundle: bundle, client: client, baseUri: baseUri);
}

Future<void> _writeToken(Directory root, String token) async {
  final file = File(
    '${root.path}${Platform.pathSeparator}${TrustAdminTokenStore.fileName}',
  );
  await file.writeAsString(token, flush: true);
}

final class _Harness {
  const _Harness({
    required this.laptop,
    required this.pi,
    required this.rogueRoot,
  });

  final _Node laptop;
  final _Node pi;
  final Directory rogueRoot;
}

final class _Node {
  const _Node({
    required this.local,
    required this.bundle,
    required this.client,
    required this.baseUri,
  });

  final LocalIdentity local;
  final TrustedDevicesBundle bundle;
  final TrustedDevicesClient client;
  final Uri baseUri;
}

final class _FakeIdentityStore implements IIdentityStore {
  _FakeIdentityStore({required this.existing});

  final LocalIdentity existing;

  @override
  Future<Result<LocalIdentity?>> read() async =>
      Success<LocalIdentity?>(existing);

  @override
  Future<Result<LocalIdentity>> createIfAbsent({required String name}) async =>
      const Failure<LocalIdentity>(InvalidOperation('identity_missing'));

  @override
  Future<Result<String?>> readRaw() async => const Success<String?>(null);
}

final class _FakeTrustedDevicesStore implements ITrustedDevicesStore {
  final Map<String, Map<String, dynamic>> documents = {};

  @override
  Future<void> write(String key, Map<String, dynamic> value) async {
    documents[key] = Map<String, dynamic>.of(value);
  }

  @override
  Future<Map<String, dynamic>?> read(String key) async {
    final document = documents[key];
    return document == null ? null : Map<String, dynamic>.of(document);
  }

  @override
  Future<List<Map<String, dynamic>>> readAll() async => [
    for (final document in documents.values) Map.of(document),
  ];

  @override
  Future<void> delete(String key) async {
    documents.remove(key);
  }
}
