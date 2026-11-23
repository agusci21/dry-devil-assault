// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/modules/trusted_devices/integrations/bt/bt_adapter.dart';

const _showPowered = '''
Controller B8:27:EB:02:09:92 (public)
	Name: faci-pi-zero
	Powered: yes
	Pairable: yes
''';

const _mgmtWithoutConnectable = '''
hci0:	Primary controller
	addr B8:27:EB:02:09:92 version 8 manufacturer 15 class 0x6c0000
	current settings: powered bondable ssp br/edr le secure-conn
''';

const _mgmtWithConnectable = '''
hci0:	Primary controller
	addr B8:27:EB:02:09:92 version 8 manufacturer 15 class 0x6c0000
	current settings: powered connectable bondable ssp br/edr le secure-conn
''';

const _hciPscan = '''
hci0:	Type: Primary  Bus: UART
	BD Address: B8:27:EB:02:09:92  ACL MTU: 1021:8  SCO MTU: 64:1
	UP RUNNING PSCAN
''';

void main() {
  test('btmgmt manda: sin connectable el adaptador no está listo', () {
    final state = BtAdapter.parse(
      show: _showPowered,
      showOk: true,
      mgmt: _mgmtWithoutConnectable,
      mgmtOk: true,
      hci: _hciPscan,
      blocked: false,
    );

    expect(state.present, isTrue);
    expect(state.powered, isTrue);
    expect(state.pairable, isTrue);
    expect(state.connectable, isFalse);
    expect(state.ready, isFalse);
    expect(state.address, 'B8:27:EB:02:09:92');
  });

  test('btmgmt con connectable deja el adaptador listo', () {
    final state = BtAdapter.parse(
      show: _showPowered,
      showOk: true,
      mgmt: _mgmtWithConnectable,
      mgmtOk: true,
      hci: '',
      blocked: false,
    );

    expect(state.connectable, isTrue);
    expect(state.ready, isTrue);
  });

  test('sin btmgmt usa PSCAN de hciconfig', () {
    final state = BtAdapter.parse(
      show: '',
      showOk: false,
      mgmt: '',
      mgmtOk: false,
      hci: _hciPscan,
      blocked: false,
    );

    expect(state.present, isTrue);
    expect(state.powered, isTrue);
    expect(state.connectable, isTrue);
    expect(state.ready, isTrue);
  });

  test('rfkill bloqueado nunca deja el adaptador listo', () {
    final state = BtAdapter.parse(
      show: _showPowered,
      showOk: true,
      mgmt: _mgmtWithConnectable,
      mgmtOk: true,
      hci: '',
      blocked: true,
    );

    expect(state.blocked, isTrue);
    expect(state.ready, isFalse);
  });
}
