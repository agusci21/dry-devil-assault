import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/widgets/dd_scroll_area.dart';
import 'package:dry_devil/modules/trusted_devices/components/trusted_devices_section/widgets/bt_peer_list.dart';
import 'package:dry_devil/modules/trusted_devices/entities/bt_peer.dart';

import '../../../../../test_helpers.dart';

void main() {
  testWidgets(
    'la lista BT no anida un scroll dentro del DdScrollArea de Ajustes',
    (tester) async {
      setViewport(tester, const Size(480, 320));
      final peers = <BtPeer>[
        const BtPeer(address: 'AA:BB:CC:DD:EE:01', name: 'Equipo 1'),
        const BtPeer(
          address: 'AA:BB:CC:DD:EE:02',
          name: 'Equipo 2',
          paired: true,
        ),
        const BtPeer(
          address: 'AA:BB:CC:DD:EE:03',
          name: 'Equipo 3',
          connected: true,
        ),
      ];

      await tester.pumpWidget(
        wrap(
          SizedBox(
            width: 480,
            height: 320,
            child: DdScrollArea(
              buttonSize: 40,
              child: BtPeerList(
                peers: peers,
                selectedAddress: '',
                onSelect: (_) {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.byType(DdScrollArea), findsOneWidget);
      expect(find.textContaining('AA:BB:CC:DD:EE:01'), findsOneWidget);
      expect(find.textContaining('AA:BB:CC:DD:EE:02'), findsOneWidget);
      expect(find.textContaining('AA:BB:CC:DD:EE:03'), findsOneWidget);
    },
  );
}
