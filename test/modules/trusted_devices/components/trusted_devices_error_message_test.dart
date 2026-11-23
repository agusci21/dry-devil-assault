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

  test('un fallo Bluetooth explica revisar el otro equipo', () {
    final message = trustedDevicesErrorMessage(
      const CouldNotExecute('trust_bt_unreachable', details: 'Host is down'),
      fallback: 'No se pudo conectar.',
    );

    expect(message, contains('Bluetooth'));
    expect(message, contains('otro equipo'));
    expect(message, isNot(contains('Host is down')));
  });

  test('el adaptador apagado o bloqueado tiene un mensaje accionable', () {
    expect(
      trustedDevicesErrorMessage(
        const CouldNotExecute('trust_bt_adapter_off'),
        fallback: 'x',
      ),
      contains('apagado'),
    );
    expect(
      trustedDevicesErrorMessage(
        const CouldNotExecute('trust_bt_adapter_blocked'),
        fallback: 'x',
      ),
      contains('rfkill'),
    );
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
