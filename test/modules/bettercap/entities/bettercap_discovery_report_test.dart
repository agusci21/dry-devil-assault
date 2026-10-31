import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/modules/bettercap/entities/bettercap_discovery_report.dart';

void main() {
  group('BettercapDiscoveryReport', () {
    test('expone los valores por defecto y compara por valor', () {
      const report = BettercapDiscoveryReport();

      expect(report.found, 0);
      expect(report.cancelled, isFalse);
      expect(report.props, [0, false]);
      expect(report, const BettercapDiscoveryReport());
      expect(report.hashCode, const BettercapDiscoveryReport().hashCode);
      expect(report, isNot(const BettercapDiscoveryReport(found: 1)));
      expect(report, isNot(const BettercapDiscoveryReport(cancelled: true)));
    });

    test('conserva los valores informados', () {
      const report = BettercapDiscoveryReport(found: 12, cancelled: true);

      expect(report.found, 12);
      expect(report.cancelled, isTrue);
      expect(report.props, [12, true]);
      expect(
        report,
        const BettercapDiscoveryReport(found: 12, cancelled: true),
      );
    });
  });
}
