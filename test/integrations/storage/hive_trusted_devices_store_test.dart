// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';

import 'package:dry_devil/integrations/storage/hive_trusted_devices_store.dart';
import 'package:dry_devil/modules/trusted_devices/entities/trusted_device.dart';
import 'package:dry_devil/modules/trusted_devices/entities/trusted_endpoint.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_protocol/pairing_domains.dart';

TrustedDevice _device(String id, PairingTransport transport) => TrustedDevice(
  id: id,
  deviceId: 'peer-$id',
  label: 'Equipo $id',
  fingerprint: 'ab' * 32,
  transport: transport == PairingTransport.http
      ? TrustTransport.http
      : TrustTransport.bluetooth,
  pairedAt: DateTime.utc(2026, 1, 2, 3, 4, 5),
  lastSeenAt: DateTime.utc(2026, 1, 3, 4, 5, 6),
  address: transport == PairingTransport.http ? '192.168.1.10' : 'AA:BB:CC',
  port: transport == PairingTransport.http ? 8765 : null,
  publicKey: List<int>.generate(32, (index) => index),
  endpoints: [
    TrustedEndpoint(
      transport: transport,
      host: transport == PairingTransport.http ? '192.168.1.10' : 'AA:BB:CC',
      port: transport == PairingTransport.http ? 8765 : null,
      priority: 1,
    ),
  ],
  lastTransport: transport,
);

void main() {
  late Directory directory;

  setUpAll(() async {
    directory = await Directory.systemTemp.createTemp('dry_devil_hive_td');
    Hive.init(directory.path);
  });

  tearDownAll(() async {
    await Hive.close();
    if (await directory.exists()) await directory.delete(recursive: true);
  });

  HiveTrustedDevicesStore openStore(String boxName) {
    addTearDown(() async {
      if (Hive.isBoxOpen(boxName)) await Hive.box<dynamic>(boxName).close();
      await Hive.deleteBoxFromDisk(boxName);
    });
    return HiveTrustedDevicesStore(boxName: boxName);
  }

  String uniqueBox(String suffix) =>
      'trusted_devices_${suffix}_${DateTime.now().microsecondsSinceEpoch}';

  test('writes, reads and deletes a device document', () async {
    final store = openStore(uniqueBox('crud'));
    final map = _device('a', PairingTransport.http).toMap();

    expect(await store.read('a'), isNull);

    await store.write('a', map);

    expect(await store.read('a'), map);
    expect(await store.read('missing'), isNull);

    await store.delete('a');

    expect(await store.read('a'), isNull);
  });

  test('readAll returns normalized documents and skips non-maps', () async {
    final boxName = uniqueBox('all');
    final store = openStore(boxName);
    final http = _device('http', PairingTransport.http);
    final bt = _device('bt', PairingTransport.bt);

    await store.write('http', http.toMap());
    await store.write('bt', bt.toMap());
    await Hive.box<dynamic>(boxName).put('not-a-map', 'ignored');

    final documents = await store.readAll();

    expect(documents, hasLength(2));
    final parsed = documents.map(TrustedDevice.fromMap).toList();
    expect(parsed, containsAll([http, bt]));
    expect((documents.first['endpoints'] as List).first, isA<Map>());
  });

  test('round-trips public key and endpoints through Hive', () async {
    final store = openStore(uniqueBox('roundtrip'));
    final device = _device('round', PairingTransport.bt);

    await store.write(device.id, device.toMap());
    final restored = TrustedDevice.fromMap((await store.read(device.id))!);

    expect(restored, device);
    expect(restored!.publicKey, device.publicKey);
    expect(restored.endpoints.single.transport, PairingTransport.bt);
  });

  test('read returns null for a non-map document', () async {
    final boxName = uniqueBox('nonmap');
    final store = openStore(boxName);

    await Hive.openBox<dynamic>(boxName);
    await Hive.box<dynamic>(boxName).put('bad', 'text');

    expect(await store.read('bad'), isNull);
  });
}
