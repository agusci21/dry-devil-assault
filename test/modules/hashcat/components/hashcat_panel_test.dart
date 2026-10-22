import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/modules/handshake/entities/handshake_session.dart';
import 'package:dry_devil/modules/hashcat/components/hashcat_panel/hashcat_panel.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_launch_data.dart';

import '../../../test_helpers.dart';

const network = HandshakeNetwork(
  bssid: 'aa:bb:cc:dd:ee:ff',
  ssid: 'MiRed',
  eapolCount: 1,
  pmkidCount: 1,
);

Widget panel(HashcatLaunchData? data) => wrap(
  SizedBox(
    height: 600,
    child: HashcatPanel(data: data),
  ),
);

void main() {
  testWidgets('shows the pending placeholder without capture data',
      (tester) async {
    await tester.pumpWidget(panel(null));
    expect(find.text('Hashcat'), findsOneWidget);
    expect(find.textContaining('Pantalla pendiente'), findsOneWidget);
    expect(find.text('Captura'), findsNothing);
  });

  testWidgets('shows capture context when launched from a capture',
      (tester) async {
    var reconnects = 0;
    const data = HashcatLaunchData(
      targetLabel: 'MiRed',
      hashPath: '/tmp/a.hc22000',
      hashCount: 2,
      networks: [network],
      autoStopped: true,
    );
    await tester.pumpWidget(
      wrap(
        SizedBox(
          height: 600,
          child: HashcatPanel(
            data: data,
            onReconnect: () => reconnects++,
            monitorMode: true,
            message: 'Adaptador restaurado',
          ),
        ),
      ),
    );
    expect(find.text('Captura'), findsOneWidget);
    expect(find.text('MiRed'), findsWidgets);
    expect(find.text('2 hashes · handshake detectado'), findsOneWidget);
    expect(find.text('/tmp/a.hc22000'), findsOneWidget);
    expect(find.text('Redes'), findsOneWidget);
    expect(find.textContaining('1 EAPOL · 1 PMKID'), findsOneWidget);
    expect(find.text('Volver a modo gestionado'), findsOneWidget);
    expect(find.text('Adaptador restaurado'), findsOneWidget);
    await tester.tap(find.text('Volver a modo gestionado'));
    expect(reconnects, 1);

    await tester.pumpWidget(
      wrap(
        SizedBox(
          height: 600,
          child: HashcatPanel(data: data, onReconnect: () {}),
        ),
      ),
    );
    expect(find.text('Reconectar WiFi'), findsOneWidget);
  });

  test('launch data exposes hashes and value equality', () {
    const data = HashcatLaunchData(
      targetLabel: 'MiRed',
      hashPath: '/tmp/a.hc22000',
      hashCount: 1,
      networks: [network],
      autoStopped: false,
    );
    expect(data.hasHashes, isTrue);
    expect(
      data,
      const HashcatLaunchData(
        targetLabel: 'MiRed',
        hashPath: '/tmp/a.hc22000',
        hashCount: 1,
        networks: [network],
        autoStopped: false,
      ),
    );
    expect(
      data,
      isNot(
        const HashcatLaunchData(
          targetLabel: 'MiRed',
          hashPath: null,
          hashCount: 1,
          networks: [],
          autoStopped: false,
        ),
      ),
    );
    expect(
      const HashcatLaunchData(
        targetLabel: 'x',
        hashPath: null,
        hashCount: 0,
        networks: [],
        autoStopped: false,
      ).hasHashes,
      isFalse,
    );
  });
}
