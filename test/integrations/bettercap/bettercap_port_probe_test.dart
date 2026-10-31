import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/integrations/bettercap/bettercap_port_probe.dart';

void main() {
  group('BettercapPortProbe', () {
    test('detecta un puerto libre', () async {
      final socket = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      final port = socket.port;
      await socket.close();
      const probe = BettercapPortProbe();

      expect(await probe.isBusy(port), isFalse);
    });

    test('detecta un puerto ocupado', () async {
      final socket = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => socket.close());
      const probe = BettercapPortProbe();

      expect(await probe.isBusy(socket.port), isTrue);
    });

    test(
      'busyPorts devuelve solo los ocupados e ignora puertos inválidos',
      () async {
        final busySocket = await ServerSocket.bind(
          InternetAddress.loopbackIPv4,
          0,
        );
        addTearDown(() => busySocket.close());
        final freeSocket = await ServerSocket.bind(
          InternetAddress.loopbackIPv4,
          0,
        );
        final freePort = freeSocket.port;
        await freeSocket.close();
        const probe = BettercapPortProbe();

        final busy = await probe.busyPorts([freePort, busySocket.port, 70000]);

        expect(busy, {busySocket.port, 70000});
      },
    );
  });
}
