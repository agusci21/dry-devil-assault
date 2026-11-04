import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/modules/control_api/services/operations/i_operation_ui_bus.dart';
import 'package:dry_devil/modules/control_api/services/operations/operation_ui_bus.dart';

void main() {
  group('OperationUiBus', () {
    test('delivers published events to listeners', () async {
      final bus = OperationUiBus();
      const event = OperationUiEvent(
        module: 'nmap',
        action: 'scan',
        phase: OperationUiPhase.output,
        data: 'Starting Nmap\n',
      );

      final received = expectLater(bus.events, emits(event));
      bus.publish(event);
      await received;
    });

    test('does not fail when there are no listeners', () {
      final bus = OperationUiBus();

      expect(
        () => bus.publish(
          const OperationUiEvent(
            module: 'system',
            action: 'ping',
            phase: OperationUiPhase.started,
          ),
        ),
        returnsNormally,
      );
    });

    test('events compare by value', () {
      const event = OperationUiEvent(
        module: 'system',
        action: 'ping',
        phase: OperationUiPhase.finished,
        data: '{"exitCode":0}',
      );
      const same = OperationUiEvent(
        module: 'system',
        action: 'ping',
        phase: OperationUiPhase.finished,
        data: '{"exitCode":0}',
      );
      const other = OperationUiEvent(
        module: 'system',
        action: 'ping',
        phase: OperationUiPhase.started,
      );

      expect(event, same);
      expect(event.hashCode, same.hashCode);
      expect(event, isNot(other));
    });
  });
}
