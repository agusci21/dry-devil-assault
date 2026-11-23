// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/modules/trusted_devices/components/trusted_devices_section/widgets/incoming_pairing_dialog.dart';
import 'package:dry_devil/modules/trusted_devices/entities/pairing_session.dart';
import 'package:dry_devil/modules/trusted_devices/entities/trusted_endpoint.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_protocol/pairing_domains.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_protocol/pairing_role.dart';

import '../../../../../test_helpers.dart';

PairingSessionView _session() => PairingSessionView(
  pairingId: 'pairing-1',
  role: PairingRole.responder,
  phase: PairingPhase.awaitingLocalConfirm,
  transport: PairingTransport.bt,
  localDeviceId: 'local-guid',
  localName: 'Dry Devil (este PC)',
  localFingerprint: 'a' * 64,
  peerDeviceId: 'peer-guid',
  peerName: 'Dry Devil (Raspberry Pi con un nombre bastante largo)',
  peerFingerprint: 'b' * 64,
  sas: '123456',
  localConfirmed: false,
  remoteConfirmed: false,
  createdAt: DateTime.utc(2026, 11, 23),
  expiresAt: DateTime.utc(2026, 11, 23, 0, 5),
  lastError: null,
  peerPublicKey: List<int>.filled(32, 1),
  peerEndpoints: const <TrustedEndpoint>[
    TrustedEndpoint(transport: PairingTransport.bt, host: 'B8:27:EB:02:09:92'),
  ],
);

void main() {
  testWidgets('el modal de solicitud entrante cabe en 480x320', (tester) async {
    setViewport(tester, const Size(480, 320));
    IncomingPairingAction? action;

    await tester.pumpWidget(
      wrap(
        Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                action = await showDialog<IncomingPairingAction>(
                  context: context,
                  builder: (_) => IncomingPairingDialog(session: _session()),
                );
              },
              child: const Text('abrir'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Solicitud de vinculación'), findsOneWidget);
    expect(find.textContaining('Bluetooth'), findsOneWidget);
    expect(find.textContaining('B8:27:EB:02:09:92'), findsOneWidget);
    expect(find.textContaining('Desde:'), findsOneWidget);
    expect(find.textContaining('123456'), findsOneWidget);
    expect(find.text('Revisar'), findsOneWidget);
    expect(find.text('Rechazar'), findsOneWidget);

    await tester.tap(find.text('Revisar'));
    await tester.pumpAndSettle();
    expect(action, IncomingPairingAction.review);
    expect(tester.takeException(), isNull);
  });
}
