import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/modules/bettercap/entities/bettercap_engine_notice.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_engine_phase.dart';

void main() {
  group('BettercapEngineNotice', () {
    test('los avisos sin datos son iguales por tipo', () {
      expect(
        const BettercapEventsConnected(),
        const BettercapEventsConnected(),
      );
      expect(const BettercapEventsGap(), const BettercapEventsGap());
      expect(const BettercapDegraded(), const BettercapDegraded());
      expect(
        const BettercapEventsDisconnected(),
        const BettercapEventsDisconnected(),
      );

      expect(
        const BettercapEventsConnected(),
        isNot(const BettercapEventsDisconnected()),
      );
      expect(
        const BettercapEventsConnected().hashCode,
        const BettercapEventsConnected().hashCode,
      );
      expect(const BettercapEventsConnected().props, isEmpty);
      expect(const BettercapEventsDisconnected().props, isEmpty);
      expect(const BettercapEventsGap().props, isEmpty);
      expect(const BettercapDegraded().props, isEmpty);
    });

    test('processExited conserva el código de salida', () {
      const notice = BettercapProcessExited(143);

      expect(notice.code, 143);
      expect(notice.props, [143]);
      expect(notice, const BettercapProcessExited(143));
      expect(notice, isNot(const BettercapProcessExited(0)));
      expect(notice.hashCode, const BettercapProcessExited(143).hashCode);
    });

    test('planAutoStopped conserva el motivo', () {
      const notice = BettercapPlanAutoStopped(BettercapStopReason.timeout);

      expect(notice.reason, BettercapStopReason.timeout);
      expect(notice.props, [BettercapStopReason.timeout]);
      expect(
        notice,
        const BettercapPlanAutoStopped(BettercapStopReason.timeout),
      );
      expect(
        notice,
        isNot(const BettercapPlanAutoStopped(BettercapStopReason.manual)),
      );
      expect(
        notice.hashCode,
        const BettercapPlanAutoStopped(BettercapStopReason.timeout).hashCode,
      );
    });
  });
}
