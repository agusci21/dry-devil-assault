import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/modules/bettercap/entities/bettercap_constants.dart';

void main() {
  group('BettercapConstants', () {
    test('respeta los límites de memoria del contrato', () {
      expect(BettercapConstants.maxTargets, 16);
      expect(BettercapConstants.maxHosts, 512);
      expect(BettercapConstants.eventsCapacity, 500);
      expect(BettercapConstants.eventsVisibleWindow, 120);
      expect(BettercapConstants.eventRawMax, 2048);
      expect(BettercapConstants.eventDetailMax, 4096);
      expect(BettercapConstants.maxTags, 32);
      expect(BettercapConstants.maxMeta, 8);
      expect(BettercapConstants.historyLimit, 50);
      expect(BettercapConstants.othersTag, 'otros');
      expect(BettercapConstants.truncatedSuffix, '…[truncado]');
      expect(BettercapConstants.exportMaxBytes, 5 * 1024 * 1024);
    });

    test('define los valores por defecto del plan', () {
      expect(BettercapConstants.discoverySeconds, 15);
      // 0 = sin límite (ver BettercapConstants.planDurationPresets).
      expect(BettercapConstants.defaultPlanMinutes, 0);
      expect(BettercapConstants.minPlanMinutes, 0);
      expect(BettercapConstants.minVersion, '2.30.0');
      expect(
        BettercapConstants.eventBatchInterval,
        const Duration(milliseconds: 250),
      );
      expect(BettercapConstants.eventsPollInterval, const Duration(seconds: 2));
      expect(
        BettercapConstants.readinessInterval,
        const Duration(milliseconds: 250),
      );
      expect(BettercapConstants.orphanWait, const Duration(seconds: 3));
      expect(
        BettercapConstants.holdToStart,
        const Duration(milliseconds: 1500),
      );
      expect(BettercapConstants.commandResponseMax, 4096);
      expect(BettercapConstants.processLines, 50);
      expect(BettercapConstants.eventsDedupWindow, 200);
    });
  });
}
