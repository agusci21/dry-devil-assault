import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/widgets/dd_button.dart';
import 'package:dry_devil/modules/bettercap/components/bettercap_panel/widgets/interface_selector.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_interface.dart';

import '../views/bettercap_views_test_helpers.dart';

const _interfaces = [
  BettercapInterface(
    name: 'eth0',
    ipv4: '192.168.1.10',
    prefixLength: 24,
    mac: '00:11:22:33:44:55',
    isDefault: true,
  ),
  BettercapInterface(
    name: 'wlan0',
    ipv4: '192.168.1.11',
    prefixLength: 24,
    mac: '00:11:22:33:44:66',
    isWireless: true,
  ),
];

const _virtual = BettercapInterface(
  name: 'docker0',
  ipv4: '172.17.0.1',
  prefixLength: 16,
  mac: '00:11:22:33:44:77',
);

void main() {
  group('BettercapInterfaceSelector', () {
    testWidgets('renderiza un botón por interfaz y selecciona', (tester) async {
      setLcdViewport(tester);
      String? selected;

      await tester.pumpWidget(
        wrapView(
          BettercapInterfaceSelector(
            interfaces: _interfaces,
            selected: 'eth0',
            onSelect: (name) => selected = name,
          ),
        ),
      );
      await tester.pump();

      final eth0 = tester.widget<DdButton>(
        find.byKey(const ValueKey<String>('bettercap-interface-eth0')),
      );
      final wlan0 = tester.widget<DdButton>(
        find.byKey(const ValueKey<String>('bettercap-interface-wlan0')),
      );
      expect(eth0.selected, isTrue);
      expect(wlan0.selected, isFalse);

      await tester.tap(
        find.byKey(const ValueKey<String>('bettercap-interface-wlan0')),
      );
      await tester.pump();

      expect(selected, 'wlan0');
      expect(tester.takeException(), isNull);
    });

    testWidgets('deshabilita todos los botones cuando corresponde', (
      tester,
    ) async {
      setLcdViewport(tester);

      await tester.pumpWidget(
        wrapView(
          BettercapInterfaceSelector(
            interfaces: _interfaces,
            selected: 'eth0',
            enabled: false,
            onSelect: (_) {},
          ),
        ),
      );
      await tester.pump();

      final eth0 = tester.widget<DdButton>(
        find.byKey(const ValueKey<String>('bettercap-interface-eth0')),
      );
      final wlan0 = tester.widget<DdButton>(
        find.byKey(const ValueKey<String>('bettercap-interface-wlan0')),
      );
      expect(eth0.onPressed, isNull);
      expect(wlan0.onPressed, isNull);
      expect(tester.takeException(), isNull);
    });

    testWidgets('muestra un aviso sin interfaces', (tester) async {
      setLcdViewport(tester);

      await tester.pumpWidget(
        wrapView(
          BettercapInterfaceSelector(
            interfaces: const [],
            selected: null,
            onSelect: (_) {},
          ),
        ),
      );
      await tester.pump();

      expect(find.text('Sin interfaces disponibles'), findsOneWidget);
      expect(
        find.byKey(const ValueKey<String>('bettercap-interface-empty')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('oculta las virtuales y las alterna con el toggle', (
      tester,
    ) async {
      setLcdViewport(tester);

      await tester.pumpWidget(
        wrapView(
          BettercapInterfaceSelector(
            interfaces: const [..._interfaces, _virtual],
            selected: 'eth0',
            onSelect: (_) {},
          ),
        ),
      );
      await tester.pump();

      const virtualKey = ValueKey<String>('bettercap-interface-docker0');
      const toggleKey = ValueKey<String>('bettercap-interfaces-virtual');
      expect(find.byKey(virtualKey), findsNothing);
      expect(tester.widget<DdButton>(find.byKey(toggleKey)).selected, isFalse);

      await tester.tap(find.byKey(toggleKey));
      await tester.pump();

      expect(find.byKey(virtualKey), findsOneWidget);
      expect(tester.widget<DdButton>(find.byKey(toggleKey)).selected, isTrue);
      expect(tester.takeException(), isNull);
    });

    testWidgets('una virtual seleccionada se muestra aunque esté oculta', (
      tester,
    ) async {
      setLcdViewport(tester);

      await tester.pumpWidget(
        wrapView(
          BettercapInterfaceSelector(
            interfaces: const [..._interfaces, _virtual],
            selected: 'docker0',
            onSelect: (_) {},
          ),
        ),
      );
      await tester.pump();

      final virtual = tester.widget<DdButton>(
        find.byKey(const ValueKey<String>('bettercap-interface-docker0')),
      );
      expect(virtual.selected, isTrue);
      expect(
        tester
            .widget<DdButton>(
              find.byKey(
                const ValueKey<String>('bettercap-interfaces-virtual'),
              ),
            )
            .selected,
        isFalse,
      );
      expect(tester.takeException(), isNull);
    });
  });
}
