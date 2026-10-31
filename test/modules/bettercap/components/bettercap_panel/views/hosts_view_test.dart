import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/errors/app_error.dart';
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

const _selectionCountKey = ValueKey<String>('bettercap-selection-count');

/// Completa el ciclo de descubrimiento en curso y deja el bucle aparcado.
Future<void> _completeDiscoveryCycle(
  WidgetTester tester,
  BettercapViewHarness harness,
) async {
  harness.engine.completeDiscovery(
    const DiscoverBettercapHostsSuccess(BettercapDiscoveryReport()),
  );
  await tester.pump();
}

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

    testWidgets('no muestra MAC ni botón de detalle', (tester) async {
      setLcdViewport(tester);
      final harness = _harness();
      await harness.startWithHosts(_hosts(3));

      await tester.pumpWidget(
        wrapView(BettercapHostsView(cubit: harness.cubit)),
      );
      await tester.pump();

      for (var index = 0; index < 3; index++) {
        expect(find.text(_mac(index)), findsNothing);
      }
      expect(find.byIcon(Icons.info_outline), findsNothing);
      expect(find.text('host2'), findsOneWidget);
      expect(find.text('10.0.0.2'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('no existen botones manuales de descubrimiento ni refresco', (
      tester,
    ) async {
      setLcdViewport(tester);
      final harness = _harness();
      await harness.startWithHosts(_hosts(1));

      await tester.pumpWidget(
        wrapView(BettercapHostsView(cubit: harness.cubit)),
      );
      await tester.pump();

      for (final key in ['bettercap-discover', 'bettercap-hosts-refresh']) {
        expect(find.byKey(ValueKey<String>(key)), findsNothing);
      }
      expect(find.text('Descubrir'), findsNothing);
      expect(find.text('Actualizar'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('el descubrimiento arranca solo al iniciar el motor', (
      tester,
    ) async {
      setLcdViewport(tester);
      final harness = _harness();
      await harness.startWithHosts(_hosts(1));

      await tester.pumpWidget(
        wrapView(BettercapHostsView(cubit: harness.cubit)),
      );
      await tester.pump();

      expect(harness.engine.discoverCalls, 1);
      expect(harness.engine.pendingDiscoveries, 1);
      expect(tester.takeException(), isNull);
    });

    testWidgets('un ciclo de descubrimiento refresca la lista sola', (
      tester,
    ) async {
      setLcdViewport(tester);
      final harness = _harness();
      await harness.startWithHosts(_hosts(1));
      harness.engine.refreshOutput = RefreshBettercapHostsSuccess(_hosts(2));

      await tester.pumpWidget(
        wrapView(BettercapHostsView(cubit: harness.cubit)),
      );
      await tester.pump();
      expect(find.byKey(_rowKey(1)), findsNothing);

      harness.engine.completeDiscovery(
        const DiscoverBettercapHostsSuccess(BettercapDiscoveryReport()),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(_rowKey(1)), findsOneWidget);
      expect(harness.engine.discoverCalls, 2);
      expect(tester.takeException(), isNull);
    });

    testWidgets('tocar una fila selecciona y vuelve a tocar la deselecciona', (
      tester,
    ) async {
      setLcdViewport(tester);
      final harness = _harness();
      await harness.startWithHosts(_hosts(2));

      await tester.pumpWidget(
        wrapView(BettercapHostsView(cubit: harness.cubit)),
      );
      await tester.pump();

      expect(find.text('0 de 16 seleccionados'), findsOneWidget);

      await tester.tap(find.byKey(_rowKey(0)));
      await tester.pump();

      expect(harness.cubit.state.targetMacs, contains(_mac(0)));
      expect(harness.cubit.state.targetCount, 1);
      expect(find.text('1 de 16 seleccionados'), findsOneWidget);
      expect(find.byIcon(Icons.check_box), findsOneWidget);

      await tester.tap(find.byKey(_rowKey(0)));
      await tester.pump();

      expect(harness.cubit.state.targetMacs, isEmpty);
      expect(find.text('0 de 16 seleccionados'), findsOneWidget);
      expect(find.byIcon(Icons.check_box), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('permite seleccionar varios hosts y refleja el contador', (
      tester,
    ) async {
      setLcdViewport(tester);
      final harness = _harness();
      await harness.startWithHosts(_hosts(2));

      await tester.pumpWidget(
        wrapView(BettercapHostsView(cubit: harness.cubit)),
      );
      await tester.pump();

      await tester.tap(find.byKey(_rowKey(0)));
      await tester.pump();
      await tester.tap(find.byKey(_rowKey(1)));
      await tester.pump();

      expect(harness.cubit.state.targetCount, 2);
      expect(harness.cubit.state.targetMacs, containsAll([_mac(0), _mac(1)]));
      expect(find.text('2 de 16 seleccionados'), findsOneWidget);
      expect(find.byIcon(Icons.check_box), findsNWidgets(2));
      expect(tester.takeException(), isNull);
    });

    testWidgets('un host sin IPv4 no se puede seleccionar', (tester) async {
      setLcdViewport(tester);
      final harness = _harness();
      await harness.startWithHosts(const [
        BettercapHost(mac: 'aa:bb:cc:dd:ee:01', ipv4: '10.0.0.2'),
        BettercapHost(mac: 'aa:bb:cc:dd:ee:02', ipv6: 'fe80::2'),
      ]);

      await tester.pumpWidget(
        wrapView(BettercapHostsView(cubit: harness.cubit)),
      );
      await tester.pump();

      expect(
        find.byKey(
          const ValueKey<String>('bettercap-host-row-aa:bb:cc:dd:ee:02'),
        ),
        findsOneWidget,
      );
      expect(find.byIcon(Icons.check_box_outline_blank), findsOneWidget);

      await tester.tap(
        find.byKey(
          const ValueKey<String>('bettercap-host-row-aa:bb:cc:dd:ee:02'),
        ),
      );
      await tester.pump();

      expect(harness.cubit.state.targetMacs, isEmpty);
      expect(find.text('0 de 16 seleccionados'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('la selección sobrevive a un refresco forzado', (tester) async {
      setLcdViewport(tester);
      final harness = _harness();
      await harness.startWithHosts(_hosts(1));

      await tester.pumpWidget(
        wrapView(BettercapHostsView(cubit: harness.cubit)),
      );
      await tester.pump();

      await tester.tap(find.byKey(_rowKey(0)));
      await tester.pump();
      expect(harness.cubit.state.targetCount, 1);

      harness.engine.refreshOutput = RefreshBettercapHostsSuccess(_hosts(2));
      await harness.cubit.refreshHosts(force: true);
      await tester.pump();

      expect(harness.cubit.state.targetMacs, contains(_mac(0)));
      expect(find.text('1 de 16 seleccionados'), findsOneWidget);
      expect(find.byKey(_rowKey(1)), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('la carga con la lista vacía usa DdProgress', (tester) async {
      setLcdViewport(tester);
      final harness = _harness();
      await harness.startWithHosts(const []);
      await _completeDiscoveryCycle(tester, harness);
      harness.engine.refreshCompleter =
          Completer<RefreshBettercapHostsOutput>();

      await tester.pumpWidget(
        wrapView(BettercapHostsView(cubit: harness.cubit)),
      );
      await tester.pump();
      expect(find.byType(DdProgress), findsNothing);

      unawaited(harness.cubit.refreshHosts(force: true));
      await tester.pump();

      expect(find.byType(DdProgress), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('sin hosts y con motor listo invita a esperar el escaneo', (
      tester,
    ) async {
      setLcdViewport(tester);
      final harness = _harness();
      await harness.startWithHosts(const []);
      await _completeDiscoveryCycle(tester, harness);

      await tester.pumpWidget(
        wrapView(BettercapHostsView(cubit: harness.cubit)),
      );
      await tester.pump();

      expect(find.text('Sin hosts todavía'), findsOneWidget);
      expect(find.text('Buscando hosts automáticamente…'), findsOneWidget);
      expect(find.byKey(_selectionCountKey), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('sin motor pide iniciarlo desde la cabecera', (tester) async {
      setLcdViewport(tester);
      final harness = _harness();
      await harness.cubit.initialize();

      await tester.pumpWidget(
        wrapView(BettercapHostsView(cubit: harness.cubit)),
      );
      await tester.pump();

      expect(find.text('Sin hosts todavía'), findsOneWidget);
      expect(
        find.text('Inicia el motor con el botón de la cabecera'),
        findsOneWidget,
      );
      expect(find.byKey(_selectionCountKey), findsNothing);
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
