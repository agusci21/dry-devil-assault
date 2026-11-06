import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/modules/field_control/entities/field_service.dart';

void main() {
  group('FieldService', () {
    test('exposes stable ids, script names and labels', () {
      const expected = <FieldService, (String, String, String)>{
        FieldService.bluetooth: (
          'bluetooth',
          'dry-devil-bluetooth',
          'Bluetooth',
        ),
        FieldService.terminal: ('terminal', 'dry-devil-terminal', 'Terminal'),
        FieldService.control: (
          'control',
          'dry-devil-control',
          'Control remoto',
        ),
        FieldService.kiosk: ('kiosk', 'dry-devil-kiosk', 'Kiosco'),
        FieldService.pairing: ('pairing', 'dry-devil-pairing', 'Pareo'),
        FieldService.display: ('display', 'dry-devil-display', 'Pantalla'),
        FieldService.dataPort: (
          'data-port',
          'dry-devil-data-port',
          'Puerto de datos',
        ),
        FieldService.poweroff: ('poweroff', 'dry-devil-poweroff', 'Apagar'),
        FieldService.field: ('field', 'dry-devil-field', 'Preparar para campo'),
      };

      expect(FieldService.values, hasLength(expected.length));
      for (final entry in expected.entries) {
        final service = entry.key;
        final (id, scriptName, label) = entry.value;
        expect(service.id, id);
        expect(service.scriptName, scriptName);
        expect(service.label, label);
        expect(service.scriptName, 'dry-devil-${service.id}');
      }
    });

    test('only poweroff and field lack a status contract', () {
      for (final service in FieldService.values) {
        final expected =
            service != FieldService.poweroff && service != FieldService.field;
        expect(service.supportsStatus, expected, reason: service.id);
      }
      expect(FieldService.poweroff.supportsStatus, isFalse);
      expect(FieldService.field.supportsStatus, isFalse);
    });
  });
}
