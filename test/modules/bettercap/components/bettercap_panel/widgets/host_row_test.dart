import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/modules/bettercap/components/bettercap_panel/widgets/host_row.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_host.dart';

import '../views/bettercap_views_test_helpers.dart';

void main() {
  group('HostRow', () {
    testWidgets('muestra IP, hostname y MAC; el vendor queda en el detalle', (
      tester,
    ) async {
      setLcdViewport(tester);
      const host = BettercapHost(
        mac: 'aa:bb:cc:dd:ee:01',
        ipv4: '10.0.0.2',
        hostname: 'nas.local',
        vendor: 'Synology',
      );

      await tester.pumpWidget(wrapView(HostRow(host: host, onDetails: () {})));
      await tester.pump();

      expect(find.text('10.0.0.2'), findsOneWidget);
      expect(find.text('nas.local'), findsOneWidget);
      expect(find.text('aa:bb:cc:dd:ee:01'), findsOneWidget);
      expect(find.text('Synology'), findsNothing);
      expect(
        find.byKey(
          const ValueKey<String>('bettercap-host-row-aa:bb:cc:dd:ee:01'),
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('el botón i abre el detalle', (tester) async {
      setLcdViewport(tester);
      const host = BettercapHost(
        mac: 'aa:bb:cc:dd:ee:03',
        ipv4: '10.0.0.4',
        hostname: 'host',
      );
      var details = 0;

      await tester.pumpWidget(
        wrapView(HostRow(host: host, onDetails: () => details++)),
      );
      await tester.pump();

      await tester.tap(
        find.byKey(
          const ValueKey<String>('bettercap-host-detail-aa:bb:cc:dd:ee:03'),
        ),
      );
      await tester.pump();

      expect(details, 1);
      expect(tester.takeException(), isNull);
    });

    testWidgets('usa el alias cuando no hay hostname', (tester) async {
      setLcdViewport(tester);
      const host = BettercapHost(
        mac: 'aa:bb:cc:dd:ee:05',
        ipv4: '10.0.0.5',
        alias: 'impresora',
      );

      await tester.pumpWidget(wrapView(HostRow(host: host)));
      await tester.pump();

      expect(find.text('impresora'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('un host sin IPv4 muestra el marcador y no rompe', (
      tester,
    ) async {
      setLcdViewport(tester);
      const host = BettercapHost(
        mac: 'aa:bb:cc:dd:ee:04',
        ipv6: 'fe80::4',
        hostname: 'solo-v6',
      );

      await tester.pumpWidget(wrapView(HostRow(host: host, onDetails: () {})));
      await tester.pump();

      expect(find.text('Sin IPv4'), findsOneWidget);
      expect(
        find.byKey(
          const ValueKey<String>('bettercap-host-detail-aa:bb:cc:dd:ee:04'),
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });
  });
}
