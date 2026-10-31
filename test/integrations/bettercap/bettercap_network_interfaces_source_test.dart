import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/integrations/bettercap/bettercap_network_interfaces_source.dart';
import 'package:dry_devil/integrations/process/i_process_runner.dart';

class FakeProcessRunner implements IProcessRunner {
  FakeProcessRunner(this.handler);

  final Future<CommandResult> Function(String executable, List<String> args)
  handler;

  @override
  Future<CommandResult> run(String executable, List<String> arguments) =>
      handler(executable, arguments);

  @override
  Future<IProcessHandle> start(String executable, List<String> arguments) {
    throw UnimplementedError('start no se usa en esta integración');
  }
}

CommandResult ok(String stdout) =>
    CommandResult(exitCode: 0, stdout: stdout, stderr: '');

CommandResult fail({String stderr = '', int exitCode = 1}) =>
    CommandResult(exitCode: exitCode, stdout: '', stderr: stderr);

const String _links = '''
1: lo: <LOOPBACK,UP,LOWER_UP> mtu 65536 qdisc noqueue state UNKNOWN mode DEFAULT group default qlen 1000\\    link/loopback 00:00:00:00:00:00 brd 00:00:00:00:00:00
2: eth0: <BROADCAST,MULTICAST,UP,LOWER_UP> mtu 1500 qdisc fq_codel state UP mode DEFAULT group default qlen 1000\\    link/ether b8:27:eb:12:34:56 brd ff:ff:ff:ff:ff:ff
3: wlan0: <BROADCAST,MULTICAST,UP,LOWER_UP> mtu 1500 qdisc noqueue state UP mode DORMANT group default qlen 1000\\    link/ether dc:a6:32:aa:bb:cc brd ff:ff:ff:ff:ff:ff
4: wlan0mon: <BROADCAST,MULTICAST,UP,LOWER_UP,MONITOR> mtu 1500 qdisc mq state UP mode DEFAULT group default qlen 1000\\    link/ieee802.11 dc:a6:32:aa:bb:cc brd ff:ff:ff:ff:ff:ff
5: eth1: <BROADCAST,MULTICAST,UP> mtu 1500 qdisc noop state DOWN mode DEFAULT group default qlen 1000\\    link/none
6: eth2: mtu 1500
7: tap0@if9: <BROADCAST,MULTICAST,UP,MONITOR> mtu 1500 qdisc noqueue state UP mode DEFAULT group default qlen 1000\\    link/ether 02:00:00:00:00:07 brd ff:ff:ff:ff:ff:ff
8: usb0: <BROADCAST,MULTICAST,UP,LOWER_UP> mtu 1500 qdisc pfifo_fast state UP mode DEFAULT group default qlen 1000\\    link/ether 02:00:00:00:00:08 brd ff:ff:ff:ff:ff:ff
basura sin formato
''';

const String _addresses = '''
1: lo    inet 127.0.0.1/8 scope host lo\\       valid_lft forever preferred_lft forever
2: eth0    inet 192.168.1.10/24 brd 192.168.1.255 scope global dynamic eth0\\       valid_lft 86390sec preferred_lft 86390sec
2: eth0    inet 192.168.1.11/24 brd 192.168.1.255 scope global secondary eth0\\       valid_lft forever preferred_lft forever
3: wlan0    inet 192.168.1.20/24 brd 192.168.1.255 scope global dynamic wlan0\\       valid_lft 86390sec preferred_lft 86390sec
3: wlan0    inet 10.0.0.5/16 brd 10.0.255.255 scope global wlan0\\       valid_lft forever preferred_lft forever
4: wlan0mon    inet 10.0.0.6/24 brd 10.0.0.255 scope global wlan0mon\\       valid_lft forever preferred_lft forever
5: eth1    inet 10.1.1.1/24 brd 10.1.1.255 scope global eth1\\       valid_lft forever preferred_lft forever
6: eth2    inet 10.2.2.2/24 brd 10.2.2.255 scope global eth2\\       valid_lft forever preferred_lft forever
7: tap0    inet 10.3.3.3/24 brd 10.3.3.255 scope global tap0\\       valid_lft forever preferred_lft forever
8: usb0    inet 172.16.0.2/24 brd 172.16.0.255 scope global usb0\\       valid_lft forever preferred_lft forever
10: virt0    inet 172.17.0.1/16 brd 172.17.255.255 scope global virt0\\       valid_lft forever preferred_lft forever
9: eth3    inet 127.0.0.9/8 scope host eth3\\       valid_lft forever preferred_lft forever
linea invalida de ip
7: tap0    inet 10.3.3.4/24 brd 10.3.3.255 scope global tap0\\       valid_lft forever preferred_lft forever
''';

const String _routes = '''
default via 192.168.1.1 dev eth0 proto dhcp src 192.168.1.10 metric 100
default dev wlan0
default
''';

Map<String, CommandResult> _happyResults() => {
  'ip -o link show': ok(_links),
  'ip -o -4 addr show': ok(_addresses),
  'ip -o -4 route show default': ok(_routes),
};

void main() {
  group('BettercapNetworkInterfacesSource', () {
    test('parsea interfaces, MAC, flags, monitor y ruta por defecto', () async {
      final source = BettercapNetworkInterfacesSource(
        processRunner: FakeProcessRunner((executable, arguments) async {
          final key = '$executable ${arguments.join(' ')}';
          return _happyResults()[key]!;
        }),
        fileExists: (path) async =>
            path.contains('/wlan0/') || path.contains('/wlan0mon/'),
      );

      final result = await source.list();

      expect(result.isSuccess, isTrue);
      final interfaces = result.valueOrNull!;
      expect(interfaces.map((entry) => entry.name), [
        'eth0',
        'wlan0',
        'wlan0mon',
        'eth1',
        'eth2',
        'tap0',
        'usb0',
        'virt0',
      ]);

      final eth0 = interfaces.first;
      expect(eth0.ipv4, '192.168.1.10');
      expect(eth0.prefixLength, 24);
      expect(eth0.mac, 'b8:27:eb:12:34:56');
      expect(eth0.isDefault, isTrue);
      expect(eth0.isWireless, isFalse);
      expect(eth0.isMonitor, isFalse);

      final wlan0 = interfaces[1];
      expect(wlan0.isWireless, isTrue);
      expect(wlan0.isDefault, isTrue);
      expect(wlan0.isMonitor, isFalse);

      final monitorByName = interfaces[2];
      expect(monitorByName.isWireless, isTrue);
      expect(monitorByName.isMonitor, isTrue);
      expect(monitorByName.mac, isEmpty);

      final monitorByFlag = interfaces[5];
      expect(monitorByFlag.isMonitor, isTrue);
      expect(monitorByFlag.mac, '02:00:00:00:00:07');

      final withoutLink = interfaces.last;
      expect(withoutLink.name, 'virt0');
      expect(withoutLink.mac, isEmpty);
      expect(withoutLink.isDefault, isFalse);
    });

    test(
      'sin inyección de fileExists consulta /sys y no es wireless',
      () async {
        final source = BettercapNetworkInterfacesSource(
          processRunner: FakeProcessRunner((executable, arguments) async {
            final key = '$executable ${arguments.join(' ')}';
            if (key == 'ip -o link show') {
              return ok(
                '2: ddtest0: <BROADCAST,MULTICAST,UP> mtu 1500 qdisc noop '
                r'state UP mode DEFAULT\    link/ether 02:00:00:00:00:01',
              );
            }
            if (key == 'ip -o -4 addr show') {
              return ok(
                '2: ddtest0    inet 192.0.2.10/24 brd 192.0.2.255 '
                r'scope global ddtest0\       valid_lft forever',
              );
            }
            return ok('');
          }),
        );

        final result = await source.list();

        expect(result.isSuccess, isTrue);
        expect(result.valueOrNull, hasLength(1));
        expect(result.valueOrNull!.single.isWireless, isFalse);
      },
    );

    test('una salida vacía devuelve una lista vacía', () async {
      final source = BettercapNetworkInterfacesSource(
        processRunner: FakeProcessRunner((executable, arguments) async {
          return ok('');
        }),
        fileExists: (path) async => false,
      );

      final result = await source.list();

      expect(result.isSuccess, isTrue);
      expect(result.valueOrNull, isEmpty);
    });

    test('un fallo de addr devuelve CouldNotExecute con detalles', () async {
      final source = BettercapNetworkInterfacesSource(
        processRunner: FakeProcessRunner((executable, arguments) async {
          final key = '$executable ${arguments.join(' ')}';
          if (key == 'ip -o -4 addr show') return fail(stderr: 'boom');
          if (key == 'ip -o -4 route show default') return fail();
          return _happyResults()[key]!;
        }),
        fileExists: (path) async => false,
      );

      final result = await source.list();

      expect(result.isFailure, isTrue);
      final error = result.errorOrNull!;
      expect(error, isA<CouldNotExecute>());
      expect(error.code, 'bettercap_interfaces');
      expect(error.message, contains('boom'));
      expect(error.message, contains('exit 1'));
    });

    test('un fallo de link devuelve Failure', () async {
      final source = BettercapNetworkInterfacesSource(
        processRunner: FakeProcessRunner((executable, arguments) async {
          final key = '$executable ${arguments.join(' ')}';
          if (key == 'ip -o link show') return fail(stderr: 'link roto');
          return _happyResults()[key]!;
        }),
        fileExists: (path) async => false,
      );

      final result = await source.list();

      expect(result.isFailure, isTrue);
      expect(result.errorOrNull!.message, contains('link roto'));
    });

    test('un fallo de route devuelve Failure', () async {
      final source = BettercapNetworkInterfacesSource(
        processRunner: FakeProcessRunner((executable, arguments) async {
          final key = '$executable ${arguments.join(' ')}';
          if (key == 'ip -o -4 route show default') {
            return fail(stderr: 'route roto', exitCode: 2);
          }
          return _happyResults()[key]!;
        }),
        fileExists: (path) async => false,
      );

      final result = await source.list();

      expect(result.isFailure, isTrue);
      expect(result.errorOrNull!.message, contains('route roto'));
    });

    test('una excepción del runner se normaliza a Failure', () async {
      final source = BettercapNetworkInterfacesSource(
        processRunner: FakeProcessRunner((executable, arguments) async {
          throw StateError('ip no disponible');
        }),
      );

      final result = await source.list();

      expect(result.isFailure, isTrue);
      expect(result.errorOrNull, isA<CouldNotExecute>());
      expect(result.errorOrNull!.message, contains('ip no disponible'));
    });
  });
}
