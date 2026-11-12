import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/modules/handshake/entities/handshake_event.dart';
import 'package:dry_devil/modules/handshake/entities/hcx_version.dart';
import 'package:dry_devil/modules/handshake/entities/wireless_interface.dart';
import 'package:dry_devil/modules/handshake/services/parser/handshake_parser.dart';

void main() {
  const parser = HandshakeParser();
  final now = DateTime.utc(2026, 1, 2, 14, 22, 1);

  group('version and tools', () {
    test('parses both tool versions', () {
      expect(
        parser.parseVersion('hcxdumptool 7.0.1-41 (C) ZeroBeat'),
        HcxVersion.v7,
      );
      expect(
        parser.parseVersion('hcxdumptool 6.2.7 (C) ZeroBeat'),
        HcxVersion.v6,
      );
      expect(parser.parseVersion('hcxpcapngtool 7.0.1\n'), HcxVersion.v7);
      expect(parser.parseVersion('no version'), isNull);
      expect(parser.parseVersion('hcxdumptool x.y'), isNull);
    });

    test('builds tool info from the first useful line', () {
      final info = parser.parseToolInfo(
        '\n hcxdumptool 7.0.1 (C) ZeroBeat\n',
        'hcxpcapngtool 7.0.1\n',
      );
      expect(info, isNotNull);
      expect(info!.version, HcxVersion.v7);
      expect(info.dumpToolVersion, 'hcxdumptool 7.0.1 (C) ZeroBeat');
      expect(info.convertToolVersion, 'hcxpcapngtool 7.0.1');
      expect(parser.parseToolInfo('nada', 'nada'), isNull);
    });
  });

  group('interfaces', () {
    test('parses phy, type, channel and monitor capabilities', () {
      final interfaces = parser.parseInterfaces(
        devicesOutput: '''
phy#0
	Interface wlan0
		ifindex 3
		type managed
		channel 6 (2437 MHz), width: 20 MHz
phy#1
	Interface wlan1
		ifindex 4
		type monitor
		channel 36 (5180 MHz), width: 80 MHz
''',
        listOutput: '''
Wiphy phy0
	Supported interface modes:
		 * IBSS
		 * managed
	Band 1:
		Frequencies:
			* 2412 MHz [1]
			* 2437 MHz [6]
Wiphy phy1
	Supported interface modes:
		 * managed
		 * monitor
	Band 1:
		Frequencies:
			* 2412 MHz [1]
	Band 2:
		Frequencies:
			* 5180 MHz [36]
''',
      );
      expect(interfaces, hasLength(2));
      expect(interfaces.first.name, 'wlan0');
      expect(interfaces.first.phy, 0);
      expect(interfaces.first.type, 'managed');
      expect(interfaces.first.channel, 6);
      expect(interfaces.first.frequencyMhz, 2437);
      expect(interfaces.first.monitorSupported, isFalse);
      expect(interfaces.first.bands, {1});
      expect(interfaces.last.name, 'wlan1');
      expect(interfaces.last.isMonitor, isTrue);
      expect(interfaces.last.monitorSupported, isTrue);
      expect(interfaces.last.bands, {1, 2});
    });

    test('handles empty and phy-less output', () {
      expect(
        parser.parseInterfaces(devicesOutput: '', listOutput: ''),
        isEmpty,
      );
      final interfaces = parser.parseInterfaces(
        devicesOutput: 'Interface wlan9\n\ttype managed',
        listOutput: 'Wiphy phy0\n * monitor',
      );
      expect(interfaces, hasLength(1));
      expect(interfaces.single.phy, isNull);
      expect(interfaces.single.monitorSupported, isFalse);
    });
  });

  group('phy supported bands', () {
    test('detects a 2.4-only adapter (Pi Zero 2 W BCM43430)', () {
      expect(
        parser.parseSupportedBands('''
Wiphy phy0
	Band 1:
		Capabilities: 0x1062
		Frequencies:
			* 2412 MHz [1] (20.0 dBm)
			* 2417 MHz [2] (20.0 dBm)
			* 2437 MHz [6] (20.0 dBm)
			* 2472 MHz [13] (20.0 dBm)
'''),
        {1},
      );
    });

    test('detects dual-band adapters and ignores unknown bands', () {
      expect(
        parser.parseSupportedBands('''
Wiphy phy1
	Band 1:
		Frequencies:
			* 2412 MHz [1] (20.0 dBm)
	Band 2:
		Frequencies:
			* 5180 MHz [36] (20.0 dBm)
	Band 4:
		Frequencies:
			* 5955 MHz [1] (20.0 dBm)
'''),
        {1, 2},
      );
      expect(parser.parseSupportedBands(''), isEmpty);
      expect(
        parser.parseSupportedBands(
          'Wiphy phy0\n\tSupported interface modes:\n',
        ),
        isEmpty,
      );
    });
  });

  group('rcascan lines', () {
    test('parses v7 rows and ignores headers or invalid channels', () {
      final ap = parser.parseScanLine(
        ' 11|08:43:02|        | -45|aabbccddeeff|MiRed',
        HcxVersion.v7,
      );
      expect(ap, isNotNull);
      expect(ap!.bssid, 'aa:bb:cc:dd:ee:ff');
      expect(ap.ssid, 'MiRed');
      expect(ap.channel, 11);
      expect(ap.frequencyMhz, 2462);
      expect(ap.signalDbm, -45);
      expect(ap.security, 'WPA/WPA2');
      expect(
        parser.parseScanLine('CHA| BEACON |RESPONSE', HcxVersion.v7),
        isNull,
      );
      expect(
        parser.parseScanLine(
          '  0|08:43:02|08:43:02| -45|aabbccddeeff|MiRed',
          HcxVersion.v7,
        ),
        isNull,
      );
      final fiveGhz = parser.parseScanLine(
        ' 36|08:43:02|08:43:02| -70|aabbccddeeff|MiRed 5G',
        HcxVersion.v7,
      );
      expect(fiveGhz!.frequencyMhz, 5180);
      expect(
        parser
            .parseScanLine(
              ' 14|08:43:02|08:43:02| -45|aabbccddeeff|Canal14',
              HcxVersion.v7,
            )!
            .frequencyMhz,
        2484,
      );
      expect(
        parser.parseScanLine(
          '200|08:43:02|08:43:02| -45|aabbccddeeff|Fuera',
          HcxVersion.v7,
        ),
        isNull,
      );
    });

    test('parses v6 fixed-column rows', () {
      final ap = parser.parseScanLine(
        ' aabbccddeeff 5180  36  -70    42       7 MiRed 5G',
        HcxVersion.v6,
      );
      expect(ap, isNotNull);
      expect(ap!.channel, 36);
      expect(ap.frequencyMhz, 5180);
      expect(ap.ssid, 'MiRed 5G');
      expect(ap.isFiveGhz, isTrue);
      expect(parser.parseScanLine('sin formato', HcxVersion.v6), isNull);
    });
  });

  group('iw scan blocks', () {
    test('parses BSS, frequency, signal, SSID and security', () {
      final accessPoints = parser.parseIwScan('''
BSS aa:bb:cc:dd:ee:01(on wlan0)
	freq: 2412
	signal: -45.4 dBm
	SSID: MiRed
	RSN:
		* Version: 1
		* Group cipher: CCMP
BSS aa:bb:cc:dd:ee:02(on wlan0)
	freq: 5180
	signal: -70.6 dBm
	SSID: MiRed 5G
	WPA:
		* Version: 1
BSS aa:bb:cc:dd:ee:03(on wlan0)
	freq: 2437
	signal: -60 dBm
	SSID: Abierta
''');

      expect(accessPoints, hasLength(3));
      expect(accessPoints.map((ap) => ap.bssid), [
        'aa:bb:cc:dd:ee:01',
        'aa:bb:cc:dd:ee:03',
        'aa:bb:cc:dd:ee:02',
      ]);
      expect(accessPoints.first.channel, 1);
      expect(accessPoints.first.frequencyMhz, 2412);
      expect(accessPoints.first.signalDbm, -45);
      expect(accessPoints.first.security, 'WPA2');
      expect(accessPoints[1].channel, 6);
      expect(accessPoints[1].security, 'abierta');
      expect(accessPoints.last.channel, 36);
      expect(accessPoints.last.isFiveGhz, isTrue);
      expect(accessPoints.last.security, 'WPA');
    });

    test('dedupes by BSSID keeping the strongest signal', () {
      final accessPoints = parser.parseIwScan('''
BSS aa:bb:cc:dd:ee:01(on wlan0)
	freq: 2412
	signal: -80 dBm
	SSID: MiRed
BSS aa:bb:cc:dd:ee:01(on wlan0)
	freq: 2412
	signal: -40 dBm
	SSID: MiRed
BSS aa:bb:cc:dd:ee:02(on wlan0)
	freq: 5180
	signal: -55 dBm
	SSID: Otra
BSS aa:bb:cc:dd:ee:02(on wlan0)
	freq: 5180
	signal: -75 dBm
	SSID: Otra
''');

      expect(accessPoints, hasLength(2));
      expect(accessPoints.first.bssid, 'aa:bb:cc:dd:ee:01');
      expect(accessPoints.first.signalDbm, -40);
      expect(accessPoints.last.signalDbm, -55);
    });

    test(
      'ignores hidden, frequency-less, unknown-channel and orphan blocks',
      () {
        final accessPoints = parser.parseIwScan('''
	freq: 2412
	SSID: Antes de BSS
BSS aa:bb:cc:dd:ee:01(on wlan0)
	freq: 2412
	signal: -45 dBm
	SSID:
BSS aa:bb:cc:dd:ee:02(on wlan0)
	signal: -50 dBm
	SSID: Sin frecuencia
BSS aa:bb:cc:dd:ee:03(on wlan0)
	freq: 6000
	signal: -50 dBm
	SSID: Fuera de banda
BSS aa:bb:cc:dd:ee:04(on wlan0)
	freq: 2484
	signal: -50 dBm
	SSID: Canal 14
''');

        expect(accessPoints, hasLength(1));
        expect(accessPoints.single.bssid, 'aa:bb:cc:dd:ee:04');
        expect(accessPoints.single.channel, 14);
        expect(accessPoints.single.frequencyMhz, 2484);
        expect(parser.parseIwScan(''), isEmpty);
      },
    );
  });

  group('nmcli terse scan rows', () {
    test('parses BSSID, SSID, channel, signal and security', () {
      final ap = parser.parseNmcliScanLine(
        r'AA\:BB\:CC\:DD\:EE\:FF:MiRed:6:70:WPA2',
      );
      expect(ap, isNotNull);
      expect(ap!.bssid, 'aa:bb:cc:dd:ee:ff');
      expect(ap.ssid, 'MiRed');
      expect(ap.channel, 6);
      expect(ap.frequencyMhz, 2437);
      expect(ap.signalDbm, -65);
      expect(ap.security, 'WPA2');
    });

    test('maps 5 GHz channels and accepts colons inside the SSID', () {
      final five = parser.parseNmcliScanLine(
        r'AA\:BB\:CC\:DD\:EE\:02:Mi\:Red:36:80:WPA2',
      );
      expect(five!.ssid, 'Mi:Red');
      expect(five.channel, 36);
      expect(five.frequencyMhz, 5180);
      expect(five.signalDbm, -60);
      expect(five.isFiveGhz, isTrue);

      final plain = parser.parseNmcliScanLine(
        'AA:BB:CC:DD:EE:03:MiRed:1:50:WPA2',
      );
      expect(plain!.ssid, 'MiRed');
      expect(plain.channel, 1);
    });

    test('parses the escaped row produced by nmcli on the Pi', () {
      final ap = parser.parseNmcliScanLine(
        r'7C\:D9\:A0\:8A\:70\:A0:WIBER_AGOSTINI:6:80:WPA1 WPA2',
      );
      expect(ap, isNotNull);
      expect(ap!.bssid, '7c:d9:a0:8a:70:a0');
      expect(ap.ssid, 'WIBER_AGOSTINI');
      expect(ap.channel, 6);
      expect(ap.signalDbm, -60);
      expect(ap.security, 'WPA1 WPA2');
    });

    test('keeps hidden and open networks', () {
      final hidden = parser.parseNmcliScanLine(
        r'AA\:BB\:CC\:DD\:EE\:04::6:40:WPA2',
      );
      expect(hidden!.ssid, isEmpty);
      expect(hidden.isHidden, isTrue);

      final open = parser.parseNmcliScanLine(
        'AA:BB:CC:DD:EE:05:Abierta:11:90:--',
      );
      expect(open!.security, 'abierta');
    });

    test('ignores empty, placeholder and malformed rows', () {
      expect(parser.parseNmcliScanLine(''), isNull);
      expect(parser.parseNmcliScanLine('--'), isNull);
      expect(parser.parseNmcliScanLine('--\\'), isNull);
      expect(parser.parseNmcliScanLine('AA:BB:CC:DD:EE:FF'), isNull);
      expect(
        parser.parseNmcliScanLine('zz:bb:cc:dd:ee:ff:MiRed:6:70:WPA2'),
        isNull,
      );
      expect(
        parser.parseNmcliScanLine('AA:BB:CC:DD:EE:FF:MiRed:x:70:WPA2'),
        isNull,
      );
      expect(
        parser.parseNmcliScanLine('AA:BB:CC:DD:EE:FF:MiRed:6:150:WPA2'),
        isNull,
      );
      expect(
        parser.parseNmcliScanLine('AA:BB:CC:DD:EE:FF:MiRed:0:70:WPA2'),
        isNull,
      );
      expect(
        parser.parseNmcliScanLine('AA:BB:CC:DD:EE:FF:MiRed:200:70:WPA2'),
        isNull,
      );
    });
  });

  group('airodump capture lines', () {
    test('detects complete WPA handshakes', () {
      final event = parser.parseAirmonCaptureLine(
        'WPA handshake: AA:BB:CC:DD:EE:FF',
        now,
      );
      expect(event, isNotNull);
      expect(event!.kind, HandshakeEventKind.complete);
      expect(event.bssid, 'aa:bb:cc:dd:ee:ff');
      expect(event.text, contains('Handshake completo'));

      final lower = parser.parseAirmonCaptureLine(
        'wpa handshake: aa-bb-cc-dd-ee-01',
        now,
      );
      expect(lower!.bssid, 'aa:bb:cc:dd:ee:01');
    });

    test('detects AP and client rows from the airodump tables', () {
      final ap = parser.parseAirmonCaptureLine(
        'AA:BB:CC:DD:EE:FF  -45       10        0    0   6  130   '
        'WPA2 CCMP   PSK  MiRed',
        now,
      );
      expect(ap, isNotNull);
      expect(ap!.kind, HandshakeEventKind.accessPoint);
      expect(ap.bssid, 'aa:bb:cc:dd:ee:ff');
      expect(ap.ssid, 'MiRed');
      expect(ap.client, isNull);

      final associated = parser.parseAirmonCaptureLine(
        'AA:BB:CC:DD:EE:FF  11:22:33:44:55:66  -45    1e- 54      0       10',
        now,
      );
      expect(associated, isNotNull);
      expect(associated!.kind, HandshakeEventKind.client);
      expect(associated.bssid, 'aa:bb:cc:dd:ee:ff');
      expect(associated.client, '11:22:33:44:55:66');

      final unassociated = parser.parseAirmonCaptureLine(
        '(not associated)   11:22:33:44:55:77  -60    0 -  1      0        4',
        now,
      );
      expect(unassociated, isNotNull);
      expect(unassociated!.kind, HandshakeEventKind.client);
      expect(unassociated.bssid, isNull);
      expect(unassociated.client, '11:22:33:44:55:77');
    });

    test('ignores the airodump table headers', () {
      expect(
        parser.parseAirmonCaptureLine(
          'BSSID              PWR  Beacons    #Data, #/s  CH   MB   '
          'ENC  CIPHER  AUTH ESSID',
          now,
        ),
        isNull,
      );
      expect(
        parser.parseAirmonCaptureLine(
          'BSSID              STATION            PWR   Rate    Lost    '
          'Frames  Notes  Probes',
          now,
        ),
        isNull,
      );
    });

    test('surfaces errors and warnings, ignores noise', () {
      final error = parser.parseAirmonCaptureLine(
        'ERROR: failed to set channel',
        now,
      );
      expect(error!.kind, HandshakeEventKind.error);

      final warning = parser.parseAirmonCaptureLine(
        'WARNING: no packets received',
        now,
      );
      expect(warning!.kind, HandshakeEventKind.warning);

      expect(
        parser.parseAirmonCaptureLine(
          'BSSID              STATION            PWR   Beacons',
          now,
        ),
        isNull,
      );
      expect(parser.parseAirmonCaptureLine('   ', now), isNull);
    });
  });

  group('capture lines', () {
    test('parses v7 complete, challenge, rogue and PMKID events', () {
      final complete = parser.parseCaptureLine(
        '14:22:01 M123  aabbccddeeff 112233445566 MiRed',
        HcxVersion.v7,
        now,
      );
      expect(complete!.kind, HandshakeEventKind.complete);
      expect(complete.text, contains('Handshake completo'));
      expect(complete.bssid, '11:22:33:44:55:66');
      expect(complete.client, 'aa:bb:cc:dd:ee:ff');
      expect(complete.ssid, 'MiRed');

      final challenge = parser.parseCaptureLine(
        '14:22:01 M12   aabbccddeeff 112233445566 MiRed',
        HcxVersion.v7,
        now,
      );
      // M1+M2 already contains both nonces and the MIC, so it is a usable
      // handshake and must trigger "detener al primer handshake".
      expect(challenge!.kind, HandshakeEventKind.complete);
      expect(challenge.text, contains('M1+M2'));

      final rogue = parser.parseCaptureLine(
        '14:22:01 M12RG aabbccddeeff 112233445566',
        HcxVersion.v7,
        now,
      );
      expect(rogue!.kind, HandshakeEventKind.eapol);
      expect(rogue.ssid, isNull);
      expect(rogue.text, contains('red oculta'));

      final rogueLong = parser.parseCaptureLine(
        '14:22:01 M12ROGUE aabbccddeeff 112233445566 MiRed',
        HcxVersion.v7,
        now,
      );
      expect(rogueLong!.kind, HandshakeEventKind.eapol);

      final pmkid = parser.parseCaptureLine(
        '14:22:01 PMKID aabbccddeeff 112233445566 MiRed',
        HcxVersion.v7,
        now,
      );
      expect(pmkid!.kind, HandshakeEventKind.pmkid);
      expect(pmkid.text, contains('PMKID capturado'));
      expect(parser.parseCaptureLine('basura', HcxVersion.v7, now), isNull);
    });

    test('parses the fixed-width 6.3.x AP table', () {
      final complete = parser.parseCaptureLine(
        ' [  6] 14:22:01 + + + + + aabbccddeeff MiRed',
        HcxVersion.v63,
        now,
      );
      expect(complete!.kind, HandshakeEventKind.complete);
      expect(complete.bssid, 'aa:bb:cc:dd:ee:ff');
      expect(complete.ssid, 'MiRed');

      final pmkid = parser.parseCaptureLine(
        ' [  6] 14:22:01 + +   + + aabbccddeeff MiRed',
        HcxVersion.v63,
        now,
      );
      expect(pmkid!.kind, HandshakeEventKind.pmkid);

      expect(
        parser.parseCaptureLine(
          ' [  6] 14:22:01           aabbccddeeff MiRed',
          HcxVersion.v63,
          now,
        ),
        isNull,
      );
    });

    test('parses v6 EAPOL, complete, PMKID and unknown ESSID', () {
      final challenge = parser.parseCaptureLine(
        '14:22:01 2437/6  aabbccddeeff 112233445566 MiRed '
        '[EAPOL:M1M2 EAPOLTIME:41 RC:65021 KDV:2]',
        HcxVersion.v6,
        now,
      );
      expect(challenge!.kind, HandshakeEventKind.complete);
      expect(challenge.ssid, 'MiRed');

      final complete = parser.parseCaptureLine(
        '14:22:01 2437/6  aabbccddeeff 112233445566 MiRed '
        '[EAPOL:M1M2M3 EAPOLTIME:41 RC:65021 KDV:2]',
        HcxVersion.v6,
        now,
      );
      expect(complete!.kind, HandshakeEventKind.complete);

      final m34 = parser.parseCaptureLine(
        '14:22:01 2437/6  aabbccddeeff 112233445566 MiRed '
        '[EAPOL:M3M4 EAPOLTIME:41 RC:65021 KDV:2]',
        HcxVersion.v6,
        now,
      );
      expect(m34!.kind, HandshakeEventKind.complete);

      final pmkid = parser.parseCaptureLine(
        '14:22:01 2437/6  aabbccddeeff 112233445566 MiRed '
        '[PMKID:00112233445566778899aabbccddeeff KDV:2]',
        HcxVersion.v6,
        now,
      );
      expect(pmkid!.kind, HandshakeEventKind.pmkid);

      final pmkidRogue = parser.parseCaptureLine(
        '14:22:01 2437/6  aabbccddeeff 112233445566 MiRed '
        '[PMKIDROGUE:00112233445566778899aabbccddeeff KDV:2]',
        HcxVersion.v6,
        now,
      );
      expect(pmkidRogue!.kind, HandshakeEventKind.pmkid);

      final hidden = parser.parseCaptureLine(
        '14:22:01 2437/6  aabbccddeeff 112233445566 '
        '[ESSID NOT RECEIVED YET] [EAPOL:M1M2 EAPOLTIME:41 RC:1 KDV:2]',
        HcxVersion.v6,
        now,
      );
      expect(hidden!.ssid, isNull);
      expect(hidden.text, contains('red oculta'));
      expect(parser.parseCaptureLine('basura', HcxVersion.v6, now), isNull);
    });

    test('surfaces receive timeouts and wrong-channel warnings', () {
      final timeout = parser.parseCaptureLine(
        '14:22:01 2437/6 WARNING RECEIVE TIMEOUT: NO PACKETS RECEIVED',
        HcxVersion.v6,
        now,
      );
      expect(timeout!.kind, HandshakeEventKind.warning);
      expect(timeout.text, contains('Sin tramas'));
      final channel = parser.parseCaptureLine(
        '14:22:01 2437/6 ERROR: 1 [INTERFACE IS NOT ON EXPECTED CHANNEL, '
        'EXPECTED: 6, DETECTED: 1]',
        HcxVersion.v6,
        now,
      );
      expect(channel!.kind, HandshakeEventKind.warning);
      expect(channel.text, contains('canal esperado'));
    });
  });

  group('stderr', () {
    test('keeps only actionable warnings and errors', () {
      expect(
        parser.parseStderrLine('failed to set monitor mode', now)!.kind,
        HandshakeEventKind.error,
      );
      expect(
        parser.parseStderrLine('warning: receive timeout', now)!.kind,
        HandshakeEventKind.warning,
      );
      expect(parser.parseStderrLine('starting hcxdumptool', now), isNull);
      expect(parser.parseStderrLine('   ', now), isNull);
    });
  });

  group('conversion', () {
    const ap = 'aabbccddeeff';
    const client = '112233445566';
    const essid = '4d69526564'; // MiRed
    const lines = [
      'WPA*01*00112233445566778899aabbccddeeff*$ap*$client*$essid***',
      'WPA*02*'
          '00112233445566778899aabbccddeeff00112233445566778899aabbccddeeff'
          '*$ap*$client*$essid*'
          '00112233445566778899aabbccddeeff00112233445566778899aabbccddeeff'
          '*00112233445566778899aabbccddeeff00112233445566778899aabbccddeeff'
          '*00',
      'WPA*02*'
          '00112233445566778899aabbccddeeff00112233445566778899aabbccddeeff'
          '*ffeeddccbbaa*$client*$essid*'
          '00112233445566778899aabbccddeeff00112233445566778899aabbccddeeff'
          '*00112233445566778899aabbccddeeff00112233445566778899aabbccddeeff'
          '*00',
    ];

    test('groups hashes and filters by target BSSID', () {
      final all = parser.parseConversion(lines);
      expect(all.hashCount, 3);
      expect(all.pmkidCount, 1);
      expect(all.eapolCount, 2);
      expect(all.essidCount, 1);
      expect(all.networks, hasLength(2));

      final filtered = parser.parseConversion(
        lines,
        targetBssid: 'AA:BB:CC:DD:EE:FF',
      );
      expect(filtered.hashCount, 2);
      expect(filtered.networks.single.bssid, 'aa:bb:cc:dd:ee:ff');
      expect(filtered.networks.single.ssid, 'MiRed');
    });

    test('ignores malformed lines and decodes hidden/invalid ESSIDs', () {
      final conversion = parser.parseConversion([
        '',
        '# comment',
        'WPA*03*aaa*$ap*$client*$essid***',
        'NOPE*01*x*$ap*$client*$essid***',
        'WPA*01*x*zzzz*$client*$essid***',
        'WPA*02*x*ffeeddccbbaa*$client***nonce*eapol*00',
        'WPA*02*x*bad*$client*zz*nonce*eapol*00',
        'WPA*02*x*ffeeddccbbaa*$client*20*nonce*eapol*00',
      ]);
      expect(conversion.hashCount, 2);
      expect(conversion.networks.single.ssid, '(red oculta)');
      expect(conversion.networks.single.pmkidCount, 0);
    });

    test('filters raw hash lines by target and keeps comments otherwise', () {
      expect(parser.filterHashLines(lines), same(lines));
      expect(
        parser.filterHashLines(lines, targetBssid: 'AA:BB:CC:DD:EE:FF'),
        hasLength(2),
      );
      expect(
        parser.filterHashLines([
          '',
          '# comment',
          'WPA*03*x*$ap*$client*$essid***',
        ], targetBssid: 'aa:bb:cc:dd:ee:ff'),
        isEmpty,
      );
    });
  });

  test('normalizes BSSID formats', () {
    expect(parser.normalizeBssid('AABBCCDDEEFF'), 'aa:bb:cc:dd:ee:ff');
    expect(parser.normalizeBssid('AA-BB-CC-DD-EE-FF'), 'aa:bb:cc:dd:ee:ff');
    expect(parser.normalizeBssid('invalid'), 'invalid');
  });

  test('parses the interface mode from iw info', () {
    expect(
      parser.parseInterfaceMode('Interface wlan1\n\ttype monitor\n'),
      WirelessInterfaceMode.monitor,
    );
    expect(
      parser.parseInterfaceMode('Interface wlan1\n\ttype managed\n'),
      WirelessInterfaceMode.managed,
    );
    expect(
      parser.parseInterfaceMode('Interface wlan1\n\ttype mesh\n'),
      WirelessInterfaceMode.unknown,
    );
    expect(
      parser.parseInterfaceMode('no type here'),
      WirelessInterfaceMode.unknown,
    );
  });
}
