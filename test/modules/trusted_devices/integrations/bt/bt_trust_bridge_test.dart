// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/trusted_devices/integrations/bt/bt_helper_scripts.dart';
import 'package:dry_devil/modules/trusted_devices/integrations/bt/bt_trust_bridge.dart';

void main() {
  late Directory temp;
  late BtTrustBridge bridge;

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('bt-trust-bridge-');
    // `true` ignora los argumentos y sale: los scripts se publican y el test
    // no depende de un adaptador Bluetooth ni de root.
    bridge = BtTrustBridge(rootPath: temp.path, pythonExecutable: 'true');
  });

  tearDown(() async {
    await bridge.stop();
    if (await temp.exists()) await temp.delete(recursive: true);
  });

  test('los helpers usan el canal 2 y el puerto 8768', () {
    expect(BtHelperScripts.channel, 2);
    expect(BtHelperScripts.defaultPort, 8768);
    expect(BtHelperScripts.bridge, contains('socket.BTPROTO_RFCOMM'));
    expect(BtHelperScripts.bridge, contains('--channel'));
    expect(BtHelperScripts.bridge, contains('--port'));
    expect(BtHelperScripts.client, contains('--mac'));
    expect(BtHelperScripts.client, contains('socket.BTPROTO_RFCOMM'));
    // El cierre RFCOMM puede llegar como RST después de la respuesta; el
    // cliente debe conservar los bytes ya recibidos.
    expect(BtHelperScripts.client, contains('if chunks:'));
  });

  test('start publica ambos scripts con permisos 0700 y 0600', () async {
    expect(bridge.isRunning, isFalse);

    final result = await bridge.start(targetPort: 8768);

    expect(result, isA<Success<bool>>());
    final bridgeFile = File('${temp.path}/bt/${BtTrustBridge.bridgeFileName}');
    final clientFile = File('${temp.path}/bt/${BtTrustBridge.clientFileName}');
    expect(await bridgeFile.exists(), isTrue);
    expect(await clientFile.exists(), isTrue);
    expect(await bridgeFile.readAsString(), BtHelperScripts.bridge);
    expect(await clientFile.readAsString(), BtHelperScripts.client);
    expect(await bridgeFile.readAsString(), isNotEmpty);
    expect(await clientFile.readAsString(), isNotEmpty);
    expect((await bridgeFile.stat()).mode & 0x1FF, 0x1C0);
    expect((await clientFile.stat()).mode & 0x1FF, 0x180);
    expect(bridge.clientScriptPath, clientFile.path);
    expect(bridge.rootPath, temp.path);
    expect(File(bridge.clientScriptPath).existsSync(), isTrue);
  });

  test('start es idempotente', () async {
    final first = await bridge.start(targetPort: 8768);
    final second = await bridge.start(targetPort: 8768);

    expect(first, isA<Success<bool>>());
    expect(second, isA<Success<bool>>());
  });

  test('stop sin start es un no-op', () async {
    await bridge.stop();

    expect(bridge.isRunning, isFalse);
    expect(Directory('${temp.path}/bt').existsSync(), isFalse);
  });

  test('stop termina el proceso y se puede repetir', () async {
    final slow = File('${temp.path}/slow-python.sh');
    await slow.writeAsString('#!/bin/sh\nexec sleep 30\n', flush: true);
    final chmod = await Process.run('chmod', <String>['755', slow.path]);
    expect(chmod.exitCode, 0);
    final running = BtTrustBridge(
      rootPath: temp.path,
      pythonExecutable: slow.path,
    );

    try {
      final started = await running.start(targetPort: 8768);
      expect(started, isA<Success<bool>>());
      expect(running.isRunning, isTrue);

      await running.stop();
      expect(running.isRunning, isFalse);
    } finally {
      await running.stop();
    }
  });
}
