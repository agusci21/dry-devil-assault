import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/modules/bettercap/entities/bettercap_engine_phase.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_stop_report.dart';

void main() {
  group('BettercapStopReport', () {
    test('usa parada manual, restaurada y sin run por defecto', () {
      const report = BettercapStopReport();

      expect(report.reason, BettercapStopReason.manual);
      expect(report.restored, isTrue);
      expect(report.failures, isEmpty);
      expect(report.runId, isNull);
      expect(report.props, [BettercapStopReason.manual, true, const [], null]);
      expect(report, const BettercapStopReport());
      expect(report.hashCode, const BettercapStopReport().hashCode);
    });

    test('compara por valor todos los campos', () {
      const report = BettercapStopReport(
        reason: BettercapStopReason.timeout,
        restored: false,
        failures: ['arp.spoof off'],
        runId: 'run-1',
      );

      expect(report.props, [
        BettercapStopReason.timeout,
        false,
        ['arp.spoof off'],
        'run-1',
      ]);
      expect(
        report,
        const BettercapStopReport(
          reason: BettercapStopReason.timeout,
          restored: false,
          failures: ['arp.spoof off'],
          runId: 'run-1',
        ),
      );
      expect(report, isNot(const BettercapStopReport(restored: false)));
      expect(report, isNot(const BettercapStopReport(runId: 'run-1')));
    });
  });
}
