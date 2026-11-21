// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/trusted_devices/components/trusted_devices_section/trusted_devices_error_message.dart';

void main() {
  test('un fallo HTTP no filtra la excepción ni el código', () {
    final message = trustedDevicesErrorMessage(
      const CouldNotExecute(
        'trust_http_unreachable',
        details: 'TimeoutException after 8 seconds',
      ),
      fallback: 'No se pudo hacer ping.',
    );

    expect(message, contains('No se pudo alcanzar al equipo'));
    expect(message, isNot(contains('TimeoutException')));
    expect(message, isNot(contains('trust_http_unreachable')));
  });

  test('un fallo Bluetooth explica que hay que emparejar', () {
    final message = trustedDevicesErrorMessage(
      const CouldNotExecute('trust_bt_unreachable', details: 'Host is down'),
      fallback: 'No se pudo conectar.',
    );

    expect(message, contains('Bluetooth'));
    expect(message, contains('Emparejá'));
    expect(message, isNot(contains('Host is down')));
  });

  test('usa el fallback para códigos desconocidos', () {
    expect(
      trustedDevicesErrorMessage(
        const InvalidOperation('something_else'),
        fallback: 'Fallback humano.',
      ),
      'Fallback humano.',
    );
  });
}
