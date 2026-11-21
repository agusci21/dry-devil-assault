// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/modules/trusted_devices/services/trust_http/trust_http_server.dart';

void main() {
  group('TrustHttpServer.parseBluetoothAddress', () {
    test('hciconfig de PC devuelve la MAC real', () {
      const output = '''
hci0:\tType: Primary  Bus: USB
\tBD Address: 60:FF:9E:01:8A:8B  ACL MTU: 1021:6  SCO MTU: 240:3
\tUP RUNNING PSCAN ISCAN
\tRX bytes:1494 acl:0 sco:0 events:85 errors:0
\tTX bytes:4779 acl:0 sco:0 commands:85 errors:0
''';

      expect(
        TrustHttpServer.parseBluetoothAddress(output),
        '60:FF:9E:01:8A:8B',
      );
    });

    test('hciconfig de Raspberry Pi devuelve la MAC real', () {
      const output = '''
hci0:\tType: Primary  Bus: UART
\tBD Address: B8:27:EB:02:09:92  ACL MTU: 1021:8  SCO MTU: 64:1
\tUP RUNNING
\tRX bytes:1152 acl:0 sco:0 events:67 errors:0
\tTX bytes:4521 acl:0 sco:0 commands:67 errors:0
''';

      expect(
        TrustHttpServer.parseBluetoothAddress(output),
        'B8:27:EB:02:09:92',
      );
    });

    test('bluetoothctl show con (public) devuelve la MAC', () {
      const output = '''
Controller 60:FF:9E:01:8A:8B (public)
\tName: dry-devil
\tAlias: dry-devil
\tClass: 0x000000
\tPowered: yes
\tDiscoverable: no
''';

      expect(
        TrustHttpServer.parseBluetoothAddress(output),
        '60:FF:9E:01:8A:8B',
      );
    });

    test('campo Address de bluetoothctl devuelve la MAC', () {
      const output = '''
Device AA:BB:CC:DD:EE:01 (public)
\tAddress: AA:BB:CC:DD:EE:01
\tName: peer
''';

      expect(
        TrustHttpServer.parseBluetoothAddress(output),
        'AA:BB:CC:DD:EE:01',
      );
    });

    test('salida basura o permiso denegado devuelve null', () {
      expect(TrustHttpServer.parseBluetoothAddress(''), isNull);
      expect(
        TrustHttpServer.parseBluetoothAddress(
          'hci0: Type: Primary Bus: USB\n'
          'Can\'t open RFCOMM: Permission denied\n'
          'No such file or directory\n',
        ),
        isNull,
      );
      expect(
        TrustHttpServer.parseBluetoothAddress(
          'Waiting to connect to bluetoothd...\n'
          'Failed to connect to bus: Operation not permitted\n',
        ),
        isNull,
      );
    });

    test('MAC inválida devuelve null', () {
      expect(
        TrustHttpServer.parseBluetoothAddress('BD Address: ZZ:ZZ:ZZ:ZZ:ZZ:ZZ'),
        isNull,
      );
      expect(
        TrustHttpServer.parseBluetoothAddress('BD Address: 60:FF:9E:01:8A'),
        isNull,
      );
      expect(
        TrustHttpServer.parseBluetoothAddress(
          'Controller 60-FF-9E-01-8A-8B (public)',
        ),
        isNull,
      );
      expect(
        TrustHttpServer.parseBluetoothAddress(
          'BD Address: 60:FF:9E:01:8A:8B:CC',
        ),
        isNull,
      );
    });
  });
}
