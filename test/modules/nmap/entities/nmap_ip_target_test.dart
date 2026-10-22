import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/modules/nmap/entities/nmap_ip_target.dart';

void main() {
  group('NmapIpTarget', () {
    test('parses a host and a CIDR network', () {
      final host = NmapIpTarget.tryParse('192.168.54.123')!;
      expect(host.octets, [192, 168, 54, 123]);
      expect(host.mask, isNull);
      expect(host.formatted, '192.168.54.123');

      final network = NmapIpTarget.tryParse('10.0.0.0/24')!;
      expect(network.octets, [10, 0, 0, 0]);
      expect(network.mask, 24);
      expect(network.formatted, '10.0.0.0/24');
    });

    test('rejects malformed values and out-of-range octets or masks', () {
      expect(NmapIpTarget.tryParse(''), isNull);
      expect(NmapIpTarget.tryParse('192.168.1'), isNull);
      expect(NmapIpTarget.tryParse('192.168.1.1/33'), isNull);
      expect(NmapIpTarget.tryParse('256.168.1.1'), isNull);
      expect(NmapIpTarget.tryParse('host.local'), isNull);
      expect(NmapIpTarget.tryParse('192.168.1.1/'), isNull);
    });

    test('steps octets with wrapping', () {
      const target = NmapIpTarget(octets: [192, 168, 54, 255]);
      expect(target.stepOctet(3, 1).formatted, '192.168.54.0');
      expect(target.stepOctet(3, -255).formatted, '192.168.54.0');
      expect(target.stepOctet(0, 1).formatted, '193.168.54.255');
      expect(target.stepOctet(0, 1).mask, isNull);
    });

    test('replaces the mask and compares by value', () {
      const target = NmapIpTarget(octets: [192, 168, 54, 123]);
      expect(target.withMask(24).formatted, '192.168.54.123/24');
      expect(target.withMask(null), target);
      expect(target, const NmapIpTarget(octets: [192, 168, 54, 123]));
      expect(
        target.hashCode,
        const NmapIpTarget(octets: [192, 168, 54, 123]).hashCode,
      );
      expect(target, isNot(const NmapIpTarget(octets: [192, 168, 54, 124])));
    });

    test('exposes the default target as a /24 subnet', () {
      expect(NmapIpTarget.defaultTarget.formatted, '192.168.54.0/24');
    });

    test('derives a /24 network from local addresses', () {
      expect(
        NmapIpTarget.localSubnet(['192.168.1.42'])?.formatted,
        '192.168.1.0/24',
      );
      expect(
        NmapIpTarget.localSubnet(['127.0.0.1', '10.1.2.3'])?.formatted,
        '10.1.2.0/24',
      );
      expect(
        NmapIpTarget.localSubnet(['8.8.8.8', '192.168.0.7'])?.formatted,
        '192.168.0.0/24',
      );
      expect(
        NmapIpTarget.localSubnet(['169.254.1.2', '100.64.0.9'])?.formatted,
        '100.64.0.0/24',
      );
      expect(NmapIpTarget.localSubnet(['127.0.0.1', 'bad']), isNull);
      expect(NmapIpTarget.localSubnet(const []), isNull);
    });

    test('clears the last octet with network24', () {
      const target = NmapIpTarget(octets: [192, 168, 1, 77]);
      expect(target.network24.formatted, '192.168.1.0/24');
    });
  });
}
