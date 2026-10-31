import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/formatters/format.dart';
import 'package:dry_devil/modules/bettercap/components/bettercap_panel/views/host_detail_view.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_host.dart';

import 'bettercap_views_test_helpers.dart';

BettercapHost _fullHost() {
  return BettercapHost(
    mac: 'aa:bb:cc:dd:ee:10',
    ipv4: '10.0.0.16',
    ipv6: 'fe80::16',
    hostname: 'nas.local',
    alias: 'nas',
    vendor: 'Synology',
    firstSeen: DateTime(2026, 10, 30, 10, 11, 12),
    lastSeen: DateTime(2026, 10, 30, 11, 12, 13),
    meta: {for (var index = 0; index < 10; index++) 'k$index': 'v$index'},
  );
}

void main() {
  group('BettercapHostDetailView', () {
    testWidgets('muestra todos los campos y acota la meta a ocho', (
      tester,
    ) async {
      setLcdViewport(tester);
      final host = _fullHost();

      await tester.pumpWidget(
        wrapView(BettercapHostDetailView(host: host, onBack: () {})),
      );
      await tester.pump();

      expect(
        find.byKey(
          const ValueKey<String>('bettercap-host-detail-aa:bb:cc:dd:ee:10'),
        ),
        findsOneWidget,
      );
      expect(find.text('10.0.0.16'), findsWidgets);
      expect(find.text('fe80::16'), findsOneWidget);
      expect(find.text('aa:bb:cc:dd:ee:10'), findsOneWidget);
      expect(find.text('nas.local'), findsWidgets);
      expect(find.text('nas'), findsOneWidget);
      expect(find.text('Synology'), findsOneWidget);
      expect(
        find.text(Format.dateTime(DateTime(2026, 10, 30, 10, 11, 12))),
        findsOneWidget,
      );
      expect(
        find.text(Format.dateTime(DateTime(2026, 10, 30, 11, 12, 13))),
        findsOneWidget,
      );
      expect(find.text('Meta (8)'), findsOneWidget);
      expect(find.text('k0:'), findsOneWidget);
      expect(find.text('k7:'), findsOneWidget);
      expect(find.text('k8:'), findsNothing);
      expect(find.text('k9:'), findsNothing);
      expect(find.text('Marcar como objetivo'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('un host sin IPv4 usa guiones y no ofrece selección', (
      tester,
    ) async {
      setLcdViewport(tester);
      const host = BettercapHost(
        mac: 'aa:bb:cc:dd:ee:20',
        ipv6: 'fe80::20',
        hostname: 'solo-v6',
      );

      await tester.pumpWidget(
        wrapView(BettercapHostDetailView(host: host, onBack: () {})),
      );
      await tester.pump();

      expect(find.text('solo-v6'), findsWidgets);
      expect(find.text('fe80::20'), findsOneWidget);
      expect(find.text('—'), findsWidgets);
      expect(
        find.textContaining('no se puede seleccionar como objetivo'),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('el botón volver llama a onBack', (tester) async {
      setLcdViewport(tester);
      const host = BettercapHost(mac: 'aa:bb:cc:dd:ee:30', ipv4: '10.0.0.30');
      var backs = 0;

      await tester.pumpWidget(
        wrapView(BettercapHostDetailView(host: host, onBack: () => backs++)),
      );
      await tester.pump();

      await tester.tap(
        find.byKey(const ValueKey<String>('bettercap-host-detail-back')),
      );
      await tester.pump();

      expect(backs, 1);
      expect(tester.takeException(), isNull);
    });
  });
}
