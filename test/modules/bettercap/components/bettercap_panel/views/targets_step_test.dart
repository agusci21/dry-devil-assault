import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/widgets/dd_button.dart';
import 'package:dry_devil/modules/bettercap/components/bettercap_panel/views/steps/targets_step.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_host.dart';

import 'bettercap_views_test_helpers.dart';

BettercapViewHarness _harness() {
  final harness = BettercapViewHarness();
  addTearDown(harness.dispose);
  return harness;
}

List<BettercapHost> _hosts(int count) {
  return [
    for (var index = 0; index < count; index++)
      BettercapHost(
        mac: _mac(index),
        ipv4: '10.0.0.${index + 1}',
        hostname: 'host${index + 1}',
      ),
  ];
}

String _mac(int index) => 'aa:bb:cc:dd:ee:${index.toString().padLeft(2, '0')}';

Future<void> _pump(
  WidgetTester tester,
  BettercapViewHarness harness, {
  VoidCallback? onOpenHosts,
}) async {
  await tester.pumpWidget(
    wrapView(
      BettercapTargetsStep(cubit: harness.cubit, onOpenHosts: onOpenHosts),
    ),
  );
  await tester.pump();
}

void main() {
  group('BettercapTargetsStep', () {
    testWidgets('sin objetivos muestra el aviso y deshabilita limpiar', (
      tester,
    ) async {
      setLcdViewport(tester);
      final harness = _harness();
      await harness.startWithHosts(_hosts(2));
      await _pump(tester, harness);

      expect(find.text('0/16 objetivos'), findsOneWidget);
      expect(
        find.text('Selecciona al menos un objetivo en la vista Hosts.'),
        findsOneWidget,
      );
      final clear = tester.widget<DdButton>(
        find.byKey(const ValueKey<String>('bettercap-plan-clear-targets')),
      );
      expect(clear.onPressed, isNull);
      expect(tester.takeException(), isNull);
    });

    testWidgets('avisa cuando se supera el máximo de objetivos', (
      tester,
    ) async {
      setLcdViewport(tester);
      final harness = _harness();
      final hosts = _hosts(17);
      await harness.startWithHosts(hosts);

      // ignore: invalid_use_of_protected_member
      harness.cubit.emit(
        harness.cubit.state.copyWith(
          targetMacs: {for (final host in hosts) host.mac},
        ),
      );
      await _pump(tester, harness);

      expect(find.text('17/16 objetivos'), findsOneWidget);
      expect(find.text('Máximo 16 objetivos'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('lista objetivos y permite quitar uno', (tester) async {
      setLcdViewport(tester);
      final harness = _harness();
      await harness.startWithHosts(_hosts(3));
      harness.cubit.toggleTarget(_mac(0));
      harness.cubit.toggleTarget(_mac(1));
      await _pump(tester, harness);

      expect(find.text('2/16 objetivos'), findsOneWidget);
      expect(
        find.byKey(ValueKey<String>('bettercap-plan-target-${_mac(0)}')),
        findsOneWidget,
      );

      await tester.tap(
        find.byKey(ValueKey<String>('bettercap-plan-target-remove-${_mac(0)}')),
      );
      await tester.pump();

      expect(harness.cubit.state.targetCount, 1);
      expect(find.text('1/16 objetivos'), findsOneWidget);
      expect(
        find.byKey(ValueKey<String>('bettercap-plan-target-${_mac(0)}')),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('limpiar borra la selección e Ir a Hosts navega', (
      tester,
    ) async {
      setLcdViewport(tester);
      final harness = _harness();
      await harness.startWithHosts(_hosts(2));
      harness.cubit.toggleTarget(_mac(0));
      var opened = 0;
      await _pump(tester, harness, onOpenHosts: () => opened++);

      await tester.tap(
        find.byKey(const ValueKey<String>('bettercap-plan-open-hosts')),
      );
      await tester.pump();
      expect(opened, 1);

      await tester.tap(
        find.byKey(const ValueKey<String>('bettercap-plan-clear-targets')),
      );
      await tester.pump();

      expect(harness.cubit.state.targetCount, 0);
      expect(find.text('0/16 objetivos'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
