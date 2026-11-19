import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/modules/handshake/entities/handshake_backend.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_band.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_config.dart';
import 'package:dry_devil/modules/handshake/entities/hcx_version.dart';
import 'package:dry_devil/modules/handshake/entities/wifi_access_point.dart';
import 'package:dry_devil/modules/handshake/services/command_builder/capture_command_builder.dart';
import 'package:dry_devil/modules/handshake/services/command_builder/hcx_command_builder.dart';

void main() {
  const resolver = CaptureCommandBuilderResolver();
  const v7 = HcxCommandBuilderV7();
  const v6 = HcxCommandBuilderV6();
  const air = AirMonCommandBuilder();
  const target = HandshakeConfig(
    interfaceName: 'wlan1',
    targets: [WifiAccessPointFixture.target],
  );
  const multi = HandshakeConfig(
    interfaceName: 'wlan1',
    targets: [WifiAccessPointFixture.target, WifiAccessPointFixture.second],
  );

  test('resolver selects the backend builder or null', () {
    expect(resolver.resolve(HandshakeBackend.hcx7), isA<HcxCommandBuilderV7>());
    expect(resolver.resolve(HandshakeBackend.hcx6), isA<HcxCommandBuilderV6>());
    expect(
      resolver.resolve(HandshakeBackend.airmon),
      isA<AirMonCommandBuilder>(),
    );
    expect(resolver.resolve(null), isNull);
    expect(v7.version, HcxVersion.v7);
    expect(v6.version, HcxVersion.v6);
    expect(v7.backend, HandshakeBackend.hcx7);
    expect(v6.backend, HandshakeBackend.hcx6);
    expect(air.backend, HandshakeBackend.airmon);
  });

  group('v7', () {
    test('builds the active rcascan discovery', () {
      final command = v7.buildScan(
        const HandshakeConfig(interfaceName: 'wlan1'),
      );
      expect(command.executable, 'hcxdumptool');
      expect(command.arguments, [
        '-i',
        'wlan1',
        '--rcascan=active',
        '--rds=3',
        '--rdt',
        '-c',
        '1a,6a,11a,36b,40b,44b,48b,149b,153b,157b,161b,165b',
        '-t',
        '2',
      ]);
      expect(command.summary, contains('canales'));
    });

    test('builds a targeted passive capture in the AP channel', () {
      final command = v7.buildCapture(target, '/tmp/a.pcapng');
      expect(command.arguments, containsAllInOrder(['-i', 'wlan1']));
      expect(command.arguments, containsAllInOrder(['-w', '/tmp/a.pcapng']));
      expect(command.arguments, containsAllInOrder(['-f', '2437']));
      expect(command.arguments, contains('--m2max=0'));
      expect(command.arguments, contains('--associationmax=0'));
      expect(command.arguments, contains('--disable_disassociation'));
      expect(command.arguments, contains('--proberesponsetx=0'));
      expect(command.summary, contains('Pasivo'));
      expect(command.summary, contains('MiRed'));
    });

    test('builds active captures without the passive flags', () {
      const config = HandshakeConfig(
        interfaceName: 'wlan1',
        targets: [WifiAccessPointFixture.target],
        passive: false,
      );
      final command = v7.buildCapture(config, '/tmp/a.pcapng');
      expect(command.arguments, contains('--m2max=3'));
      expect(command.arguments, contains('--associationmax=3'));
      expect(command.arguments, contains('--proberesponsetx=1'));
      expect(command.arguments, isNot(contains('--m2max=0')));
      expect(command.summary, contains('Activo'));
    });

    test('adds --exitoneapol when stopping at the first handshake', () {
      const config = HandshakeConfig(
        interfaceName: 'wlan1',
        targets: [WifiAccessPointFixture.target],
        stopAfterFirstHandshake: true,
      );
      final command = v7.buildCapture(config, '/tmp/a.pcapng');
      expect(command.arguments, contains('--exitoneapol=15'));
    });

    test('does not add --exitoneapol to a global capture', () {
      const config = HandshakeConfig(
        interfaceName: 'wlan1',
        stopAfterFirstHandshake: true,
      );
      final command = v7.buildCapture(config, '/tmp/a.pcapng');
      expect(command.arguments, isNot(contains('--exitoneapol=15')));
    });

    test('uses band-specific channel plans when there is no target', () {
      final auto = v7.buildCapture(
        const HandshakeConfig(interfaceName: 'wlan1'),
        '/tmp/a.pcapng',
      );
      expect(auto.arguments, contains('-F'));
      expect(auto.arguments, containsAllInOrder(['-t', '10']));
      expect(auto.arguments, contains('--errormax=100'));
      expect(auto.summary, contains('Sin objetivo'));

      final only24 = v7.buildCapture(
        const HandshakeConfig(
          interfaceName: 'wlan1',
          band: HandshakeBand.only24,
        ),
        '/tmp/a.pcapng',
      );
      expect(only24.arguments, containsAllInOrder(['-c', '1a,6a,11a']));

      final only5 = v7.buildCapture(
        const HandshakeConfig(
          interfaceName: 'wlan1',
          band: HandshakeBand.only5,
        ),
        '/tmp/a.pcapng',
      );
      expect(only5.arguments.join(' '), contains('36b'));
    });
  });

  group('v6', () {
    test('builds the legacy rcascan discovery', () {
      final command = v6.buildScan(
        const HandshakeConfig(interfaceName: 'wlan0'),
      );
      expect(command.arguments, ['-i', 'wlan0', '--do_rcascan', '-s', '4']);
      expect(command.summary, contains('2,4/5 GHz'));
    });

    test('builds a targeted passive capture by frequency', () {
      final command = v6.buildCapture(target, '/tmp/a.pcapng');
      expect(command.arguments, containsAllInOrder(['-o', '/tmp/a.pcapng']));
      expect(command.arguments, containsAllInOrder(['-c', '2437']));
      expect(command.arguments, contains('--disable_deauthentication'));
      expect(command.arguments, contains('--disable_ap_attacks'));
      expect(command.arguments, contains('--disable_client_attacks'));
      expect(command.summary, contains('Pasivo'));
    });

    test('builds active and band-specific variants', () {
      const active = HandshakeConfig(
        interfaceName: 'wlan1',
        targets: [WifiAccessPointFixture.target],
        passive: false,
      );
      final activeCommand = v6.buildCapture(active, '/tmp/a.pcapng');
      expect(
        activeCommand.arguments,
        isNot(contains('--disable_deauthentication')),
      );
      expect(activeCommand.summary, contains('Activo'));

      final auto = v6.buildCapture(
        const HandshakeConfig(interfaceName: 'wlan1'),
        '/tmp/a.pcapng',
      );
      expect(auto.arguments, containsAllInOrder(['-s', '4']));
      expect(auto.summary, contains('Sin objetivo'));

      final only24 = v6.buildCapture(
        const HandshakeConfig(
          interfaceName: 'wlan1',
          band: HandshakeBand.only24,
        ),
        '/tmp/a.pcapng',
      );
      expect(only24.arguments, containsAllInOrder(['-s', '2']));

      final only5 = v6.buildCapture(
        const HandshakeConfig(
          interfaceName: 'wlan1',
          band: HandshakeBand.only5,
        ),
        '/tmp/a.pcapng',
      );
      expect(only5.arguments, containsAllInOrder(['-s', '3']));
    });
  });

  group('airmon', () {
    test('scans with a continuous managed-mode nmcli loop', () {
      final command = air.buildScan(
        const HandshakeConfig(interfaceName: 'wlan0'),
      );
      expect(command.executable, 'sh');
      expect(command.arguments, [
        '-c',
        'while :; do\n'
            '  nmcli -t -f BSSID,SSID,CHAN,SIGNAL,SECURITY device wifi list '
            'ifname wlan0 --rescan yes\n'
            '  sleep 4\n'
            'done',
      ]);
      expect(command.summary, contains('nmcli'));
    });

    test('captures with the exact airodump-ng arguments', () {
      final command = air.buildCapture(target, '/tmp/capture-01');

      expect(command.executable, 'airodump-ng');
      expect(command.arguments, [
        '--bssid',
        'aa:bb:cc:dd:ee:ff',
        '--channel',
        '6',
        '--write',
        '/tmp/capture-01',
        '--output-format',
        'pcap',
        '--write-interval',
        '1',
        'wlan1mon',
      ]);
      expect(command.summary, contains('Pasivo'));
      expect(command.summary, contains('MiRed'));
      expect(command.summary, contains('.22000'));
    });

    test('uses aireplay-ng for active captures, never airodump --deauth', () {
      const config = HandshakeConfig(
        interfaceName: 'wlan1',
        targets: [WifiAccessPointFixture.target],
        passive: false,
      );
      final command = air.buildCapture(config, '/tmp/capture-01');
      expect(command.arguments, isNot(contains('--deauth')));
      expect(command.summary, contains('Activo'));

      final deauth = air.buildDeauth(
        config,
        'wlan1mon',
        target: WifiAccessPointFixture.target,
      )!;
      expect(deauth.executable, 'aireplay-ng');
      expect(deauth.arguments, [
        '--deauth',
        '10',
        '-a',
        'aa:bb:cc:dd:ee:ff',
        'wlan1mon',
      ]);
      expect(deauth.summary, contains('Activo'));
      expect(air.buildDeauth(config, 'wlan1mon', target: null), isNull);
      expect(
        air.buildDeauth(
          const HandshakeConfig(interfaceName: 'wlan1', passive: false),
          'wlan1mon',
          target: WifiAccessPointFixture.target,
        ),
        isNotNull,
      );
    });

    test('builds one injection test against the monitor interface', () {
      final command = air.buildInjectionTest(target, 'wlan1mon');
      expect(command.executable, 'aireplay-ng');
      expect(command.arguments, ['--test', 'wlan1mon']);
      expect(command.summary, contains('inyección'));
    });

    test('builds one --bssid per target and unique channels', () {
      final command = air.buildCapture(multi, '/tmp/capture-01');
      expect(command.arguments, [
        '--bssid',
        'aa:bb:cc:dd:ee:ff',
        '--bssid',
        'aa:bb:cc:dd:ee:02',
        '--channel',
        '6,36',
        '--write',
        '/tmp/capture-01',
        '--output-format',
        'pcap',
        '--write-interval',
        '1',
        'wlan1mon',
      ]);
      expect(command.summary, contains('2 objetivos'));
    });

    test('omits bssid and channel for a global capture', () {
      final command = air.buildCapture(
        const HandshakeConfig(interfaceName: 'wlan1'),
        '/tmp/capture-01',
      );
      expect(command.arguments, isNot(contains('--bssid')));
      expect(command.arguments, isNot(contains('--channel')));
    });

    test('uses the selected band for global captures', () {
      final auto = air.buildCapture(
        const HandshakeConfig(interfaceName: 'wlan1'),
        '/tmp/capture-01',
      );
      expect(auto.arguments, containsAllInOrder(['--band', 'abg']));
      final only24 = air.buildCapture(
        const HandshakeConfig(
          interfaceName: 'wlan1',
          band: HandshakeBand.only24,
        ),
        '/tmp/capture-01',
      );
      expect(only24.arguments, containsAllInOrder(['--band', 'bg']));
      final only5 = air.buildCapture(
        const HandshakeConfig(
          interfaceName: 'wlan1',
          band: HandshakeBand.only5,
        ),
        '/tmp/capture-01',
      );
      expect(only5.arguments, containsAllInOrder(['--band', 'a']));
    });

    test('keeps an existing monitor interface and supports no target', () {
      final command = air.buildCapture(
        const HandshakeConfig(interfaceName: 'wlan1mon'),
        '/tmp/capture-01',
      );
      expect(command.arguments, isNot(contains('--bssid')));
      expect(command.arguments.last, 'wlan1mon');
      expect(command.summary, contains('Sin objetivo'));
    });
  });
}

abstract final class WifiAccessPointFixture {
  static const target = WifiAccessPoint(
    bssid: 'aa:bb:cc:dd:ee:ff',
    ssid: 'MiRed',
    channel: 6,
    frequencyMhz: 2437,
    signalDbm: -45,
  );

  static const second = WifiAccessPoint(
    bssid: 'aa:bb:cc:dd:ee:02',
    ssid: 'MiRed 5G',
    channel: 36,
    frequencyMhz: 5180,
    signalDbm: -60,
  );
}
