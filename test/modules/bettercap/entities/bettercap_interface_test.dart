import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/modules/bettercap/entities/bettercap_interface.dart';

void main() {
  group('BettercapInterface', () {
    const interface = BettercapInterface(
      name: 'eth0',
      ipv4: '192.168.1.10',
      prefixLength: 24,
      mac: 'b8:27:eb:12:34:56',
      isDefault: true,
    );

    test('expone el CIDR de la interfaz', () {
      expect(interface.cidr, '192.168.1.10/24');
    });

    test('compara por valor', () {
      expect(
        interface,
        const BettercapInterface(
          name: 'eth0',
          ipv4: '192.168.1.10',
          prefixLength: 24,
          mac: 'b8:27:eb:12:34:56',
          isDefault: true,
        ),
      );
      expect(interface.hashCode, interface.hashCode);
      expect(interface, isNot(interface.copyWith(name: 'eth1')));
      expect(interface, isNot(interface.copyWith(prefixLength: 16)));
      expect(interface, isNot(interface.copyWith(isWireless: true)));
      expect(interface, isNot(interface.copyWith(isMonitor: true)));
      expect(interface, isNot(interface.copyWith(isDefault: false)));
    });

    test('copyWith reemplaza solo los campos indicados', () {
      final changed = interface.copyWith(
        name: 'wlan0',
        ipv4: '10.0.0.5',
        prefixLength: 16,
        mac: 'aa:bb:cc:dd:ee:ff',
        isWireless: true,
        isMonitor: true,
        isDefault: false,
      );

      expect(changed.name, 'wlan0');
      expect(changed.ipv4, '10.0.0.5');
      expect(changed.prefixLength, 16);
      expect(changed.mac, 'aa:bb:cc:dd:ee:ff');
      expect(changed.isWireless, isTrue);
      expect(changed.isMonitor, isTrue);
      expect(changed.isDefault, isFalse);
      expect(changed.cidr, '10.0.0.5/16');
      expect(changed.props, [
        'wlan0',
        '10.0.0.5',
        16,
        'aa:bb:cc:dd:ee:ff',
        true,
        true,
        false,
      ]);

      final unchanged = interface.copyWith();
      expect(unchanged, interface);
    });
  });
}
