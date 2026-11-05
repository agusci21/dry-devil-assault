import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/modules/wifi_hotspot/entities/hotspot_config.dart';

void main() {
  group('HotspotConfig', () {
    test('uses the documented defaults', () {
      const config = HotspotConfig();

      expect(config.ssid, '');
      expect(config.password, '');
      expect(config.hidden, isTrue);
      expect(config.enabled, isFalse);
      expect(config.interfaceName, 'wlan0');
      expect(config.channel, 6);
      expect(config.ipAddress, '10.42.0.1');
      expect(config.prefixLength, 24);
      expect(config.hasCredentials, isFalse);
    });

    test('roundtrips through toMap/fromMap', () {
      const config = HotspotConfig(
        ssid: 'DryDevil-ABC123',
        password: 'Str0ng!Pass',
        hidden: false,
        enabled: true,
        interfaceName: 'wlan1',
        channel: 11,
        ipAddress: '192.168.50.1',
        prefixLength: 20,
      );

      final restored = HotspotConfig.fromMap(config.toMap());

      expect(restored, config);
      expect(config.toMap(), <String, Object?>{
        'ssid': 'DryDevil-ABC123',
        'password': 'Str0ng!Pass',
        'hidden': false,
        'enabled': true,
        'interfaceName': 'wlan1',
        'channel': 11,
        'ipAddress': '192.168.50.1',
        'prefixLength': 20,
      });
    });

    test('fromMap returns defaults for a missing document', () {
      expect(HotspotConfig.fromMap(null), const HotspotConfig());
      expect(HotspotConfig.fromMap(<String, Object?>{}), const HotspotConfig());
    });

    test('fromMap tolerates malformed values and coerces strings', () {
      final parsed = HotspotConfig.fromMap(<String, Object?>{
        'ssid': 42,
        'password': false,
        'hidden': 'true',
        'enabled': 1,
        'interfaceName': '  ',
        'channel': '11',
        'ipAddress': ' 192.168.1.1 ',
        'prefixLength': '20',
      });

      expect(parsed.ssid, '');
      expect(parsed.password, '');
      expect(parsed.hidden, isTrue);
      expect(parsed.enabled, isTrue);
      expect(parsed.interfaceName, 'wlan0');
      expect(parsed.channel, 11);
      expect(parsed.ipAddress, '192.168.1.1');
      expect(parsed.prefixLength, 20);

      final fallback = HotspotConfig.fromMap(<String, Object?>{
        'hidden': 'nope',
        'enabled': '0',
        'channel': 'not-a-number',
        'prefixLength': 99,
      });
      expect(fallback.hidden, isTrue);
      expect(fallback.enabled, isFalse);
      expect(fallback.channel, HotspotConfig.defaultChannel);
      expect(fallback.prefixLength, HotspotConfig.defaultPrefixLength);

      final falseStrings = HotspotConfig.fromMap(<String, Object?>{
        'hidden': 'false',
      });
      expect(falseStrings.hidden, isFalse);
    });

    test('copyWith replaces only the provided fields', () {
      const base = HotspotConfig(ssid: 'one', password: 'secret');
      final changed = base.copyWith(
        ssid: 'two',
        password: 'changed',
        hidden: false,
        enabled: true,
        interfaceName: 'wlan9',
        channel: 3,
        ipAddress: '10.0.0.1',
        prefixLength: 16,
      );

      expect(changed.ssid, 'two');
      expect(changed.password, 'changed');
      expect(changed.hidden, isFalse);
      expect(changed.enabled, isTrue);
      expect(changed.interfaceName, 'wlan9');
      expect(changed.channel, 3);
      expect(changed.ipAddress, '10.0.0.1');
      expect(changed.prefixLength, 16);
      expect(base.copyWith(), base);
      expect(changed.hasCredentials, isTrue);
    });

    test('builds the WiFi QR payload escaping special characters', () {
      const config = HotspotConfig(ssid: 'Dry;Devil,:', password: r'p:a,s"d\x');

      expect(
        config.wifiQrPayload,
        r'WIFI:T:WPA;S:Dry\;Devil\,\:;P:p\:a\,s\"d\\x;H:true;;',
      );
      expect(
        config.copyWith(hidden: false).wifiQrPayload,
        r'WIFI:T:WPA;S:Dry\;Devil\,\:;P:p\:a\,s\"d\\x;H:false;;',
      );
    });

    test('exposes the control and pairing URIs', () {
      const config = HotspotConfig(ipAddress: '10.42.0.1');

      expect(config.controlUri, Uri.parse('http://10.42.0.1:8766'));
      expect(config.pairingUri, config.toPairingUri());
      final pairing = config.toPairingUri(
        port: 8767,
        tls: true,
        token: 'a b&c+d',
      );
      expect(pairing.scheme, 'drydevil');
      expect(pairing.host, 'pair');
      expect(pairing.queryParameters, <String, String>{
        'v': '1',
        'host': '10.42.0.1',
        'port': '8767',
        'tls': '1',
        'token': 'a b&c+d',
      });
    });
  });
}
