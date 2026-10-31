import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/modules/bettercap/components/bettercap_panel/views/steps/environment_step.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_host.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_interface.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_engine/input_output/list_interfaces/list_interfaces_output.dart';

import 'bettercap_views_test_helpers.dart';

BettercapViewHarness _harness() {
  final harness = BettercapViewHarness();
  addTearDown(harness.dispose);
  return harness;
}

const List<BettercapHost> _hosts = [
  BettercapHost(mac: 'aa:bb:cc:dd:ee:01', ipv4: '10.0.0.1', hostname: 'pc'),
];

Future<void> _pump(WidgetTester tester, BettercapViewHarness harness) async {
  await tester.pumpWidget(
    wrapView(BettercapEnvironmentStep(cubit: harness.cubit)),
  );
  await tester.pump();
}

void main() {
  group('BettercapEnvironmentStep', () {
    testWidgets('muestra entorno, motor y explicación del laboratorio', (
      tester,
    ) async {
      setLcdViewport(tester);
      final harness = _harness();
      await harness.startWithHosts(_hosts);
      await _pump(tester, harness);

      expect(find.text('wlan0'), findsOneWidget);
      expect(find.text('5 min'), findsOneWidget);
      expect(find.text('Motor: Listo'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('la duración respeta los límites 1..30', (tester) async {
      setLcdViewport(tester);
      final harness = _harness();
      await harness.startWithHosts(_hosts);
      await _pump(tester, harness);

      await tester.tap(
        find.byKey(const ValueKey<String>('bettercap-duration-inc')),
      );
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump();

      expect(harness.cubit.state.draft.durationMinutes, 6);
      expect(find.text('6 min'), findsOneWidget);

      harness.cubit.updateDraft(
        harness.cubit.state.draft.copyWith(durationMinutes: 1),
      );
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump();
      await tester.tap(
        find.byKey(const ValueKey<String>('bettercap-duration-dec')),
      );
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump();

      expect(harness.cubit.state.draft.durationMinutes, 1);
      expect(tester.takeException(), isNull);
    });

    testWidgets('el selector cambia de interfaz', (tester) async {
      setLcdViewport(tester);
      final harness = _harness();
      await harness.startWithHosts(_hosts);
      harness.engine.interfacesOutput = const ListBettercapInterfacesSuccess([
        BettercapInterface(
          name: 'wlan0',
          ipv4: '10.0.0.10',
          prefixLength: 24,
          mac: '00:11:22:33:44:55',
          isDefault: true,
        ),
        BettercapInterface(
          name: 'eth1',
          ipv4: '10.0.1.10',
          prefixLength: 24,
          mac: '00:11:22:33:44:66',
        ),
      ]);
      await harness.cubit.refreshInterfaces();
      await _pump(tester, harness);

      await tester.tap(
        find.byKey(const ValueKey<String>('bettercap-interface-eth1')),
      );
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump();

      expect(harness.cubit.state.selectedInterface, 'eth1');
      expect(harness.cubit.state.draft.interfaceName, 'eth1');
      expect(tester.takeException(), isNull);
    });
  });
}
