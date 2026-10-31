import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/widgets/dd_button.dart';
import 'package:dry_devil/core/widgets/dd_progress.dart';
import 'package:dry_devil/modules/bettercap/components/bettercap_panel/views/hosts_view.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_discovery_report.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_host.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_engine/input_output/discover_hosts/discover_hosts_output.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_engine/input_output/refresh_hosts/refresh_hosts_output.dart';

import 'bettercap_views_test_helpers.dart';

BettercapViewHarness _harness() {
  final harness = BettercapViewHarness();
  addTearDown(harness.dispose);
  return harness;
}

List<BettercapHost> _hosts(int count, {int start = 0}) {
  return [
    for (var index = start; index < start + count; index++)
      BettercapHost(
        mac: 'aa:bb:cc:dd:ee:${index.toString().padLeft(2, '0')}',
        ipv4: '10.0.0.${index + 1}',
        hostname: 'host${index + 1}',
        vendor: 'Vendor${index + 1}',
      ),
  ];
}

String _mac(int index) => 'aa:bb:cc:dd:ee:${index.toString().padLeft(2, '0')}';

ValueKey<String> _rowKey(int index) =>
    ValueKey<String>('bettercap-host-row-${_mac(index)}');

void main() {
  group('BettercapHostsView', () {
    testWidgets('renderiza todos los hosts sin paginar', (tester) async {
      setLcdViewport(tester);
      final harness = _harness();
      await harness.startWithHosts(_hosts(7));

      await tester.pumpWidget(
        wrapView(BettercapHostsView(cubit: harness.cubit)),
      );
      await tester.pump();

      for (var index = 0; index < 7; index++) {
        expect(find.byKey(_rowKey(index)), findsOneWidget);
      }
      expect(find.textContaining('Página'), findsNothing);
      expect(
        find.byKey(const ValueKey<String>('bettercap-hosts-page-down')),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('el botón i abre el detalle del host', (tester) async {
      setLcdViewport(tester);
      final harness = _harness();
      await harness.startWithHosts(_hosts(3));
      BettercapHost? opened;

      await tester.pumpWidget(
        wrapView(
          BettercapHostsView(
            cubit: harness.cubit,
            onOpenDetail: (host) => opened = host,
          ),
        ),
      );
      await tester.pump();

      await tester.tap(
        find.byKey(ValueKey<String>('bettercap-host-detail-${_mac(1)}')),
      );
      await tester.pump();

      expect(opened?.mac, _mac(1));
      expect(tester.takeException(), isNull);
    });

    testWidgets('descubrir muestra Cancelar y permite cancelar', (
      tester,
    ) async {
      setLcdViewport(tester);
      final harness = _harness();
      await harness.startWithHosts(const []);
      harness.engine.discoverCompleter =
          Completer<DiscoverBettercapHostsOutput>();

      await tester.pumpWidget(
        wrapView(BettercapHostsView(cubit: harness.cubit)),
      );
      await tester.pump();

      await tester.tap(
        find.byKey(const ValueKey<String>('bettercap-discover')),
      );
      await tester.pump();
      expect(harness.engine.discoverCalls, 1);
      expect(find.text('Cancelar'), findsOneWidget);

      await tester.tap(find.text('Cancelar'));
      await tester.pump();
      expect(harness.engine.cancelCalls, 1);

      harness.engine.discoverCompleter!.complete(
        const DiscoverBettercapHostsSuccess(BettercapDiscoveryReport()),
      );
      await tester.pumpAndSettle();
      expect(find.text('Descubrir'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('actualizar refresca la lista', (tester) async {
      setLcdViewport(tester);
      final harness = _harness();
      await harness.startWithHosts(_hosts(1));
      harness.engine.refreshOutput = RefreshBettercapHostsSuccess(_hosts(2));

      await tester.pumpWidget(
        wrapView(BettercapHostsView(cubit: harness.cubit)),
      );
      await tester.pump();

      await tester.tap(
        find.byKey(const ValueKey<String>('bettercap-hosts-refresh')),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(_rowKey(1)), findsOneWidget);
      expect(harness.engine.refreshCalls, greaterThan(0));
      expect(tester.takeException(), isNull);
    });

    testWidgets('con el motor detenido deshabilita las acciones', (
      tester,
    ) async {
      setLcdViewport(tester);
      final harness = _harness();

      await tester.pumpWidget(
        wrapView(BettercapHostsView(cubit: harness.cubit)),
      );
      await tester.pump();

      final discover = tester.widget<DdButton>(
        find.byKey(const ValueKey<String>('bettercap-discover')),
      );
      final refresh = tester.widget<DdButton>(
        find.byKey(const ValueKey<String>('bettercap-hosts-refresh')),
      );
      expect(discover.onPressed, isNull);
      expect(refresh.onPressed, isNull);
      expect(tester.takeException(), isNull);
    });

    testWidgets('la carga con la lista vacía usa DdProgress', (tester) async {
      setLcdViewport(tester);
      final harness = _harness();
      await harness.startWithHosts(const []);
      harness.engine.refreshCompleter =
          Completer<RefreshBettercapHostsOutput>();

      await tester.pumpWidget(
        wrapView(BettercapHostsView(cubit: harness.cubit)),
      );
      await tester.pump();

      unawaited(harness.cubit.refreshHosts(force: true));
      await tester.pump();

      expect(find.byType(DdProgress), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('sin hosts muestra el estado vacío', (tester) async {
      setLcdViewport(tester);
      final harness = _harness();
      await harness.startWithHosts(const []);

      await tester.pumpWidget(
        wrapView(BettercapHostsView(cubit: harness.cubit)),
      );
      await tester.pump();

      expect(find.text('Sin hosts todavía'), findsOneWidget);
      expect(find.text('Pulsa Descubrir para buscar hosts'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('muestra el error y reintenta el refresco', (tester) async {
      setLcdViewport(tester);
      final harness = _harness();
      await harness.startWithHosts(const []);
      harness.engine.refreshOutput = const RefreshBettercapHostsFailed(
        CouldNotExecute('bettercap_api_connection'),
      );
      await harness.cubit.refreshHosts(force: true);

      await tester.pumpWidget(
        wrapView(BettercapHostsView(cubit: harness.cubit)),
      );
      await tester.pump();

      expect(find.text('Sin conexión con el motor'), findsOneWidget);
      expect(find.text('Reintentar'), findsOneWidget);

      harness.engine.refreshOutput = RefreshBettercapHostsSuccess(_hosts(1));

      await tester.tap(find.text('Reintentar'));
      await tester.pumpAndSettle();

      expect(find.byKey(_rowKey(0)), findsOneWidget);
      expect(find.text('Reintentar'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });
}
