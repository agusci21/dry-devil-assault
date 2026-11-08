import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/modules/field_control/entities/field_service.dart';
import 'package:dry_devil/modules/field_control/entities/field_service_status.dart';

void main() {
  group('FieldServiceStatus', () {
    test('uses safe defaults', () {
      const status = FieldServiceStatus(FieldService.autostart);

      expect(status.service, FieldService.autostart);
      expect(status.installed, isFalse);
      expect(status.enabled, isFalse);
      expect(status.active, isFalse);
      expect(status.detail, isEmpty);
      expect(status.remainingSeconds, 0);
    });

    test('compares by value and includes every field in props', () {
      const status = FieldServiceStatus(
        FieldService.pairing,
        installed: true,
        enabled: true,
        active: true,
        detail: 'remaining=30s',
        remainingSeconds: 30,
      );
      const same = FieldServiceStatus(
        FieldService.pairing,
        installed: true,
        enabled: true,
        active: true,
        detail: 'remaining=30s',
        remainingSeconds: 30,
      );

      expect(status, same);
      expect(status.hashCode, same.hashCode);
      expect(status.props, <Object?>[
        FieldService.pairing,
        true,
        true,
        true,
        'remaining=30s',
        30,
        true,
        '',
        false,
      ]);

      expect(status, isNot(const FieldServiceStatus(FieldService.bluetooth)));
      expect(
        status,
        isNot(
          const FieldServiceStatus(
            FieldService.pairing,
            installed: true,
            enabled: true,
            active: true,
            detail: 'remaining=30s',
            remainingSeconds: 29,
          ),
        ),
      );
    });
  });
}
