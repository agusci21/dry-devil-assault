// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/trusted_devices/integrations/bt/bt_trust_channel.dart';

void main() {
  late Directory temp;
  late String capturePath;
  late String responsePath;
  late String exitCodePath;

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('bt-trust-channel-');
    capturePath = '${temp.path}/captured-request.bin';
    responsePath = '${temp.path}/response.bin';
    exitCodePath = '${temp.path}/exit-code.txt';
  });

  tearDown(() async {
    if (await temp.exists()) await temp.delete(recursive: true);
  });

  /// Cliente Python fake: guarda stdin, lee la respuesta y el exit code de
  /// archivos. No toca Bluetooth ni red.
  Future<String> createFakeClient() async {
    final script = File('${temp.path}/fake_client.py');
    await script.writeAsString(
      'import pathlib\n'
      'import sys\n'
      '\n'
      'request = sys.stdin.buffer.read()\n'
      'pathlib.Path(${jsonEncode(capturePath)}).write_bytes(request)\n'
      'exit_code = int(pathlib.Path(${jsonEncode(exitCodePath)}).read_text().strip())\n'
      'if exit_code != 0:\n'
      '    sys.stderr.write("fake client failed\\n")\n'
      '    sys.stderr.flush()\n'
      '    raise SystemExit(exit_code)\n'
      'response = pathlib.Path(${jsonEncode(responsePath)}).read_bytes()\n'
      'sys.stdout.buffer.write(response)\n'
      'sys.stdout.buffer.flush()\n',
      flush: true,
    );
    return script.path;
  }

  Future<void> configureFake(String response, {int exitCode = 0}) async {
    await File(responsePath).writeAsBytes(utf8.encode(response), flush: true);
    await File(exitCodePath).writeAsString('$exitCode', flush: true);
  }

  String httpResponse(int status, String reason, String body) {
    final bytes = utf8.encode(body);
    return 'HTTP/1.1 $status $reason\r\n'
        'Content-Type: application/json\r\n'
        'Content-Length: ${bytes.length}\r\n'
        'Connection: close\r\n'
        '\r\n'
        '$body';
  }

  test('200 con JSON devuelve status, bytes y objeto parseado', () async {
    final scriptPath = await createFakeClient();
    const responseBody = '{"ok":true}';
    await configureFake(httpResponse(200, 'OK', responseBody));
    final channel = BtTrustChannel(clientScriptPath: scriptPath);

    final result = await channel.post(
      mac: 'AA:BB:CC:DD:EE:FF',
      path: '/trust/ping',
      body: utf8.encode('{"n":1}'),
    );

    expect(result, isA<Success<BtTrustResponse>>());
    final response = (result as Success<BtTrustResponse>).value;
    expect(response.statusCode, 200);
    expect(response.json, <String, dynamic>{'ok': true});
    expect(utf8.decode(response.bodyBytes), responseBody);
  });

  test(
    'la peticion cruda lleva POST, Host, Content-Length y body exacto',
    () async {
      final scriptPath = await createFakeClient();
      await configureFake(httpResponse(200, 'OK', '{"ok":true}'));
      final channel = BtTrustChannel(clientScriptPath: scriptPath);
      final body = utf8.encode('{"n":1}');

      await channel.post(
        mac: 'AA:BB:CC:DD:EE:FF',
        path: '/trust/ping',
        body: body,
      );

      final raw = await File(capturePath).readAsBytes();
      final text = utf8.decode(raw);
      expect(text, contains('POST /trust/ping HTTP/1.1\r\n'));
      expect(text, contains('Host: 127.0.0.1:8768\r\n'));
      expect(text, contains('Content-Length: ${body.length}\r\n'));
      final separator = text.indexOf('\r\n\r\n');
      expect(separator, greaterThan(0));
      expect(raw.sublist(separator + 4), orderedEquals(body));
    },
  );

  test(
    '409 con sobre de error devuelve InvalidOperation con su code',
    () async {
      final scriptPath = await createFakeClient();
      const responseBody =
          '{"error":{"code":"pairing_rejected","message":"rechazado"}}';
      await configureFake(httpResponse(409, 'Conflict', responseBody));
      final channel = BtTrustChannel(clientScriptPath: scriptPath);

      final result = await channel.post(
        mac: 'AA:BB:CC:DD:EE:FF',
        path: '/trust/pairing/request',
        body: utf8.encode('{}'),
      );

      expect(result, isA<Failure<BtTrustResponse>>());
      final error = (result as Failure<BtTrustResponse>).error;
      expect(error, isA<InvalidOperation>());
      expect(error.code, 'pairing_rejected');
    },
  );

  test('status no 2xx sin sobre devuelve trust_bt_status_<code>', () async {
    final scriptPath = await createFakeClient();
    await configureFake(httpResponse(500, 'Internal Server Error', ''));
    final channel = BtTrustChannel(clientScriptPath: scriptPath);

    final result = await channel.post(
      mac: 'AA:BB:CC:DD:EE:FF',
      path: '/trust/ping',
      body: const <int>[],
    );

    expect(result, isA<Failure<BtTrustResponse>>());
    final error = (result as Failure<BtTrustResponse>).error;
    expect(error, isA<CouldNotExecute>());
    expect(error.code, 'trust_bt_status_500');
  });

  test('exit code distinto de cero devuelve trust_bt_unreachable', () async {
    final scriptPath = await createFakeClient();
    await configureFake('', exitCode: 3);
    final channel = BtTrustChannel(clientScriptPath: scriptPath);

    final result = await channel.post(
      mac: 'AA:BB:CC:DD:EE:FF',
      path: '/trust/ping',
      body: utf8.encode('{}'),
    );

    expect(result, isA<Failure<BtTrustResponse>>());
    final error = (result as Failure<BtTrustResponse>).error;
    expect(error, isA<CouldNotExecute>());
    expect(error.code, 'trust_bt_unreachable');
  });

  test('un cuerpo no JSON conserva los bytes y json queda null', () async {
    final scriptPath = await createFakeClient();
    const responseBody = '{"ok":';
    await configureFake(httpResponse(200, 'OK', responseBody));
    final channel = BtTrustChannel(clientScriptPath: scriptPath);

    final result = await channel.post(
      mac: 'AA:BB:CC:DD:EE:FF',
      path: '/trust/pairing/confirm',
      body: const <int>[1, 2, 3],
    );

    expect(result, isA<Success<BtTrustResponse>>());
    final response = (result as Success<BtTrustResponse>).value;
    expect(response.json, isNull);
    expect(utf8.decode(response.bodyBytes), responseBody);
  });

  test(
    'una respuesta que no es HTTP devuelve trust_bt_invalid_response',
    () async {
      final scriptPath = await createFakeClient();
      await configureFake('esto no es una respuesta HTTP');
      final channel = BtTrustChannel(clientScriptPath: scriptPath);

      final result = await channel.post(
        mac: 'AA:BB:CC:DD:EE:FF',
        path: '/trust/ping',
        body: const <int>[],
      );

      expect(result, isA<Failure<BtTrustResponse>>());
      final error = (result as Failure<BtTrustResponse>).error;
      expect(error, isA<InvalidOperation>());
      expect(error.code, 'trust_bt_invalid_response');
    },
  );

  test('MAC invalida falla antes de ejecutar el helper', () async {
    final channel = BtTrustChannel(
      clientScriptPath: '${temp.path}/missing-client.py',
    );

    final result = await channel.post(
      mac: 'AA:BB',
      path: '/trust/ping',
      body: utf8.encode('{}'),
    );

    expect(result, isA<Failure<BtTrustResponse>>());
    final error = (result as Failure<BtTrustResponse>).error;
    expect(error, isA<InvalidOperation>());
    expect(error.code, 'trust_bt_invalid_mac');
    expect(File(capturePath).existsSync(), isFalse);
  });
}
