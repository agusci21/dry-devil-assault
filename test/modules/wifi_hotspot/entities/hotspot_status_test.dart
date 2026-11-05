import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/modules/wifi_hotspot/entities/hotspot_config.dart';
import 'package:dry_devil/modules/wifi_hotspot/entities/hotspot_status.dart';

void main() {
  group('HotspotStatus', () {
    test('compares by value and defaults hasSsh to false', () {
      const config = HotspotConfig(ipAddress: '10.42.0.1');
      const status = HotspotStatus(running: true, config: config);
      const same = HotspotStatus(running: true, config: config);

      expect(status, same);
      expect(status.hashCode, same.hashCode);
      expect(status.hasSsh, isFalse);
      expect(HotspotStatus.unitName, 'dry-devil-hotspot.service');
    });

    test('delegates the pairing URI to the config', () {
      const config = HotspotConfig(ipAddress: '10.42.0.1');
      const status = HotspotStatus(running: true, config: config, hasSsh: true);

      expect(
        status.toPairingUri(port: 9000, tls: true, token: 'tok'),
        config.toPairingUri(port: 9000, tls: true, token: 'tok'),
      );
      expect(status.toPairingUri(), config.pairingUri);
    });
  });
}
