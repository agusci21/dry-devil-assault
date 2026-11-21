// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:dry_devil/modules/trusted_devices/components/trusted_devices_section/cubit/trusted_devices_state.dart';
import 'package:dry_devil/modules/trusted_devices/entities/trusted_device.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('BT form is valid without local adapter or bridge', () {
    const state = TrustedDevicesState(
      transport: TrustTransport.bluetooth,
      peerAddress: 'AA:BB:CC:DD:EE:FF',
    );

    expect(state.hasBluetoothAdapter, isFalse);
    expect(state.bluetoothAvailable, isFalse);
    expect(state.formValid, isTrue);
    expect(state.canStart, isTrue);
  });
}
