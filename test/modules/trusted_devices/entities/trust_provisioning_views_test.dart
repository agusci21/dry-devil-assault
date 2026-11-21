import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/modules/trusted_devices/entities/trust_provisioning_views.dart';
import 'package:dry_devil/modules/trusted_devices/services/trust_protocol/trust_provisioning_payloads.dart';

void main() {
  test('ProvisioningApplyView round-trip sin PSK', () {
    final view = ProvisioningApplyView(
      provisioningId: 'p-1',
      state: ProvisioningApplyState.applied,
      appliedKinds: const <ProvisioningKind>[
        ProvisioningKind.wifi,
        ProvisioningKind.bluetooth,
      ],
      missingKinds: const <ProvisioningKind>[],
      expiresAt: DateTime.utc(2026, 11, 21, 12),
      ssid: 'Casa',
      bluetoothAddress: 'AA:BB:CC:DD:EE:FF',
    );

    final parsed = ProvisioningApplyView.fromMap(
      Map<String, dynamic>.from(view.toMap()),
    );
    expect(parsed, isNotNull);
    expect(parsed!.state, ProvisioningApplyState.applied);
    expect(parsed.appliedKinds, view.appliedKinds);
    expect(parsed.ssid, 'Casa');
    expect(parsed.bluetoothAddress, 'AA:BB:CC:DD:EE:FF');
    expect(parsed.toMap().containsKey('psk'), isFalse);
  });

  test('ProvisioningApplyView rechaza un estado desconocido', () {
    expect(
      ProvisioningApplyView.fromMap(<String, dynamic>{
        'provisioning_id': 'p-1',
        'state': 'invented',
        'applied_kinds': <String>[],
        'missing_kinds': <String>[],
        'expires_at': '2026-11-21T12:00:00Z',
      }),
      isNull,
    );
  });
}
