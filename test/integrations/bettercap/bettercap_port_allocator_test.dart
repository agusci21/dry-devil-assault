import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/integrations/bettercap/bettercap_port_allocator.dart';

void main() {
  group('BettercapPortAllocator', () {
    test('devuelve un puerto libre en loopback', () async {
      final port = await BettercapPortAllocator().allocate();

      expect(port, greaterThan(0));
      final socket = await ServerSocket.bind(
        InternetAddress.loopbackIPv4,
        port,
      );
      await socket.close();
    });

    test('normaliza un fallo de bind a CouldNotExecute', () async {
      final allocator = BettercapPortAllocator(
        binder: () async => throw const SocketException('sin loopback'),
      );

      await expectLater(
        allocator.allocate(),
        throwsA(
          isA<CouldNotExecute>().having(
            (error) => error.code,
            'code',
            'bettercap_api_port',
          ),
        ),
      );
    });
  });
}
