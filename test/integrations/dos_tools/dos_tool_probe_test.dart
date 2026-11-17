import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/integrations/dos_tools/dos_tool_probe.dart';
import 'package:dry_devil/integrations/process/i_process_runner.dart';
import 'package:dry_devil/modules/dos/entities/dos_capabilities.dart';
import 'package:dry_devil/modules/dos/entities/dos_technique_spec.dart';

typedef RunnerHandler = Future<CommandResult> Function(
  String executable,
  List<String> arguments,
);

final class FakeProcessRunner implements IProcessRunner {
  FakeProcessRunner(this.handler);

  final RunnerHandler handler;
  final List<String> calls = <String>[];

  @override
  Future<CommandResult> run(String executable, List<String> arguments) {
    calls.add('$executable ${arguments.join(' ')}'.trim());
    return handler(executable, arguments);
  }

  @override
  Future<IProcessHandle> start(String executable, List<String> arguments) {
    throw UnimplementedError('start no se usa en el probe de capacidades');
  }
}

CommandResult ok(String stdout) =>
    CommandResult(exitCode: 0, stdout: stdout, stderr: '');

CommandResult fail({String stderr = '', int exitCode = 1}) =>
    CommandResult(exitCode: exitCode, stdout: '', stderr: stderr);

const String _links = r'''
1: lo: <LOOPBACK,UP,LOWER_UP> mtu 65536 qdisc noqueue state UNKNOWN mode DEFAULT group default qlen 1000\    link/loopback 00:00:00:00:00:00 brd 00:00:00:00:00:00
2: eth0: <BROADCAST,MULTICAST,UP,LOWER_UP> mtu 1500 qdisc fq_codel state UP mode DEFAULT group default qlen 1000\    link/ether b8:27:eb:12:34:56 brd ff:ff:ff:ff:ff:ff
3: wlan0: <BROADCAST,MULTICAST,UP,LOWER_UP> mtu 1500 qdisc noqueue state UP mode DORMANT group default qlen 1000\    link/ether dc:a6:32:aa:bb:cc brd ff:ff:ff:ff:ff:ff
4: wlan0mon: <BROADCAST,MULTICAST,UP,LOWER_UP,MONITOR> mtu 1500 qdisc mq state UP mode DEFAULT group default qlen 1000\    link/ieee802.11 dc:a6:32:aa:bb:cc brd ff:ff:ff:ff:ff:ff
5: tap0@if9: <BROADCAST,MULTICAST,UP> mtu 1500 qdisc noqueue state UP mode DEFAULT group default qlen 1000\    link/ether 02:00:00:00:00:07 brd ff:ff:ff:ff:ff:ff
6: usb0: <BROADCAST,MULTICAST,UP,LOWER_UP> mtu 1500 qdisc pfifo_fast state UP mode DEFAULT group default qlen 1000\    link/ether 02:00:00:00:00:08 brd ff:ff:ff:ff:ff:ff
7: lo: <LOOPBACK,UP,LOWER_UP> mtu 65536 qdisc noqueue state UNKNOWN mode DEFAULT group default qlen 1000\    link/loopback 00:00:00:00:00:00 brd 00:00:00:00:00:00
basura sin formato
''';

const String _iwDev = '''
phy#0
	Interface wlan0
		ifindex 3
		wdev 0x1
		addr dc:a6:32:aa:bb:cc
		type managed
		channel 36 (5180 MHz), width: 80 MHz, center1: 5210 MHz
phy#1
	Interface wlan1mon
		ifindex 4
		wdev 0x2
		addr dc:a6:32:aa:bb:dd
		type monitor
		channel 6 (2437 MHz), width: 20 MHz
	Interface p2p-dev-wlan1
		wdev 0x3
		addr dc:a6:32:aa:bb:dd
		type P2P-device
''';

RunnerHandler _happyHandler({String? missingBinary}) {
  return (executable, arguments) async {
    switch (executable) {
      case 'id':
        return ok('0');
      case 'ip':
        return ok(_links);
      case 'iw':
        return fail(stderr: 'iw no instalado');
      case 'which':
        final binary = arguments.single;
        return binary == missingBinary ? fail() : ok('/usr/bin/$binary');
      default:
        return ok('$executable 1.2.3\nmás detalle');
    }
  };
}

void main() {
  group('DosToolProbe', () {
    test('parsea ip -o link show y excluye lo y sufijos @', () async {
      final runner = FakeProcessRunner(_happyHandler());
      final probe = DosToolProbe(
        processRunner: runner,
        sysfsInterfaces: () => throw StateError('no debe usarse sysfs'),
      );

      final result = await probe.probe();

      expect(result.isSuccess, isTrue);
      final capabilities = result.valueOrNull!;
      expect(capabilities.interfaces, [
        'eth0',
        'wlan0',
        'wlan0mon',
        'tap0',
        'usb0',
      ]);
      expect(capabilities.monitorInterfaces, isEmpty);
      expect(runner.calls.where((call) => call.startsWith('ip ')), [
        'ip -o link show',
      ]);
    });

    test('solo usa id, which, ip, iw y los binarios sondeados', () async {
      final runner = FakeProcessRunner(_happyHandler());
      final probe = DosToolProbe(
        processRunner: runner,
        sysfsInterfaces: () => const <String>[],
      );

      await probe.probe();

      const allowed = <String>{
        'id',
        'which',
        'ip',
        'iw',
        'hping3',
        'nping',
        'siege',
        'slowhttptest',
        'yersinia',
        'arping',
        'macof',
        'mdk4',
        'aireplay-ng',
      };
      for (final call in runner.calls) {
        expect(allowed, contains(call.split(' ').first), reason: call);
      }
    });

    test('una salida vacía de ip devuelve lista vacía sin sysfs', () async {
      var sysfsCalls = 0;
      final probe = DosToolProbe(
        processRunner: FakeProcessRunner((executable, arguments) async {
          if (executable == 'id') return ok('0');
          if (executable == 'ip') return ok('');
          if (executable == 'which') return ok('/usr/bin/${arguments.single}');
          return ok('version');
        }),
        sysfsInterfaces: () {
          sysfsCalls++;
          return const <String>['eth0'];
        },
      );

      final capabilities = (await probe.probe()).valueOrNull!;

      expect(capabilities.interfaces, isEmpty);
      expect(sysfsCalls, 0);
    });

    test('si ip falla usa sysfs y normaliza los nombres', () async {
      final probe = DosToolProbe(
        processRunner: FakeProcessRunner((executable, arguments) async {
          if (executable == 'id') return ok('0');
          if (executable == 'ip') return fail(stderr: 'ip no disponible');
          if (executable == 'which') return ok('/usr/bin/${arguments.single}');
          return ok('version');
        }),
        sysfsInterfaces: () => const <String>[
          'lo',
          'eth0',
          'wlan0@if3',
          '',
          '   ',
          'eth0',
        ],
      );

      final capabilities = (await probe.probe()).valueOrNull!;

      expect(capabilities.interfaces, ['eth0', 'wlan0']);
      expect(capabilities.monitorInterfaces, isEmpty);
    });

    test('si ip y sysfs fallan devuelve lista vacía sin lanzar', () async {
      final probe = DosToolProbe(
        processRunner: FakeProcessRunner((executable, arguments) async {
          if (executable == 'id') return ok('0');
          if (executable == 'ip') throw StateError('ip roto');
          if (executable == 'which') return ok('/usr/bin/${arguments.single}');
          return ok('version');
        }),
        sysfsInterfaces: () => throw Exception('sysfs ilegible'),
      );

      final result = await probe.probe();

      expect(result.isSuccess, isTrue);
      expect(result.valueOrNull!.interfaces, isEmpty);
    });

    test('detecta root y las herramientas de recursos', () async {
      final probe = DosToolProbe(
        processRunner: FakeProcessRunner(_happyHandler()),
        sysfsInterfaces: () => const <String>[],
      );

      final capabilities = (await probe.probe()).valueOrNull!;

      expect(capabilities.isRoot, isTrue);
      for (final toolId in [
        DosToolId.hping3,
        DosToolId.nping,
        DosToolId.siege,
        DosToolId.slowhttptest,
        DosToolId.yersinia,
        DosToolId.arping,
        DosToolId.macof,
        DosToolId.mdk4,
        DosToolId.aireplayNg,
      ]) {
        expect(
          capabilities.statusFor(toolId)?.installed,
          isTrue,
          reason: toolId.name,
        );
        expect(
          capabilities.statusFor(toolId)?.version,
          isNotNull,
          reason: toolId.name,
        );
      }
    });

    test(
      'sin root y con un binario ausente lo reporta como no instalado',
      () async {
        final probe = DosToolProbe(
          processRunner: FakeProcessRunner((executable, arguments) async {
            if (executable == 'id') return fail(stderr: 'no root');
            if (executable == 'which') {
              return arguments.single == 'yersinia'
                  ? fail()
                  : ok('/usr/bin/${arguments.single}');
            }
            if (executable == 'ip') return ok(_links);
            return ok('version');
          }),
          sysfsInterfaces: () => const <String>[],
        );

        final capabilities = (await probe.probe()).valueOrNull!;

        expect(capabilities.isRoot, isFalse);
        expect(capabilities.isInstalled(DosToolId.yersinia), isFalse);
        expect(capabilities.isInstalled(DosToolId.arping), isTrue);
        expect(capabilities.isInstalled(DosToolId.macof), isTrue);
      },
    );
  });

  group('DosToolProbe iw', () {
    test('parsea iw dev y separa gestionadas de monitores', () async {
      final runner = FakeProcessRunner((executable, arguments) async {
        if (executable == 'id') return ok('0');
        if (executable == 'ip') return ok(_links);
        if (executable == 'iw') return ok(_iwDev);
        if (executable == 'which') return ok('/usr/bin/${arguments.single}');
        return ok('version');
      });
      final probe = DosToolProbe(
        processRunner: runner,
        sysfsInterfaces: () => const <String>[],
      );

      final capabilities = (await probe.probe()).valueOrNull!;

      expect(runner.calls, contains('iw dev'));
      expect(capabilities.iwAvailable, isTrue);
      expect(capabilities.monitorInterfaces, ['wlan1mon']);
      expect(capabilities.monitorableInterfaces, ['wlan0']);
      expect(capabilities.hasWirelessInterface, isTrue);

      expect(capabilities.wirelessInterfaces, hasLength(3));
      final managed = capabilities.wirelessInterfaces[0];
      expect(managed.name, 'wlan0');
      expect(managed.type, DosWirelessInterfaceType.managed);
      expect(managed.phy, '0');
      expect(managed.channel, 36);
      expect(managed.frequencyMhz, 5180);

      final monitor = capabilities.wirelessInterfaces[1];
      expect(monitor.name, 'wlan1mon');
      expect(monitor.type, DosWirelessInterfaceType.monitor);
      expect(monitor.phy, '1');
      expect(monitor.channel, 6);
      expect(monitor.frequencyMhz, 2437);

      final p2p = capabilities.wirelessInterfaces[2];
      expect(p2p.name, 'p2p-dev-wlan1');
      expect(p2p.type, DosWirelessInterfaceType.other);
      expect(p2p.isMonitorable, isFalse);
    });

    test('si iw falla deja listas vacías y lo marca no disponible', () async {
      final probe = DosToolProbe(
        processRunner: FakeProcessRunner((executable, arguments) async {
          if (executable == 'id') return ok('0');
          if (executable == 'ip') return ok(_links);
          if (executable == 'iw') return fail(stderr: 'iw no instalado');
          if (executable == 'which') return ok('/usr/bin/${arguments.single}');
          return ok('version');
        }),
        sysfsInterfaces: () => const <String>[],
      );

      final result = await probe.probe();

      expect(result.isSuccess, isTrue);
      final capabilities = result.valueOrNull!;
      expect(capabilities.iwAvailable, isFalse);
      expect(capabilities.wirelessInterfaces, isEmpty);
      expect(capabilities.monitorInterfaces, isEmpty);
      expect(capabilities.monitorableInterfaces, isEmpty);
      expect(capabilities.hasWirelessInterface, isFalse);
    });

    test('si iw lanza, el probe sigue y no propaga la excepción', () async {
      final probe = DosToolProbe(
        processRunner: FakeProcessRunner((executable, arguments) async {
          if (executable == 'id') return ok('0');
          if (executable == 'ip') return ok(_links);
          if (executable == 'iw') throw StateError('iw roto');
          if (executable == 'which') return ok('/usr/bin/${arguments.single}');
          return ok('version');
        }),
        sysfsInterfaces: () => const <String>[],
      );

      final result = await probe.probe();

      expect(result.isSuccess, isTrue);
      final capabilities = result.valueOrNull!;
      expect(capabilities.iwAvailable, isFalse);
      expect(capabilities.hasWirelessInterface, isFalse);
      expect(capabilities.interfaces, isNotEmpty);
    });

    test('una salida de iw sin interfaces mantiene iw disponible', () async {
      final probe = DosToolProbe(
        processRunner: FakeProcessRunner((executable, arguments) async {
          if (executable == 'id') return ok('0');
          if (executable == 'ip') return ok(_links);
          if (executable == 'iw') return ok('');
          if (executable == 'which') return ok('/usr/bin/${arguments.single}');
          return ok('version');
        }),
        sysfsInterfaces: () => const <String>[],
      );

      final capabilities = (await probe.probe()).valueOrNull!;

      expect(capabilities.iwAvailable, isTrue);
      expect(capabilities.wirelessInterfaces, isEmpty);
    });
  });
}
