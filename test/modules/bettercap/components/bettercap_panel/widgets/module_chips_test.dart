import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/modules/bettercap/components/bettercap_panel/widgets/module_chips.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_execution.dart';

import '../views/bettercap_views_test_helpers.dart';

void main() {
  group('ModuleChips', () {
    testWidgets('sin módulos muestra el estado vacío', (tester) async {
      setLcdViewport(tester);

      await tester.pumpWidget(wrapView(const ModuleChips(modules: [])));
      await tester.pump();

      expect(find.text('Sin módulos activos'), findsOneWidget);
      expect(
        find.byKey(const ValueKey<String>('bettercap-module-chips')),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('distingue módulos activos e inactivos por clave', (
      tester,
    ) async {
      setLcdViewport(tester);

      await tester.pumpWidget(
        wrapView(
          const ModuleChips(
            modules: [
              BettercapModuleState(name: 'arp.spoof', running: true),
              BettercapModuleState(name: 'dns.spoof', running: false),
            ],
          ),
        ),
      );
      await tester.pump();

      expect(
        find.byKey(const ValueKey<String>('bettercap-module-arp.spoof')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey<String>('bettercap-module-dns.spoof')),
        findsOneWidget,
      );
      expect(find.text('arp.spoof'), findsOneWidget);
      expect(find.text('dns.spoof'), findsOneWidget);
      expect(find.byIcon(Icons.check_circle), findsOneWidget);
      expect(find.byIcon(Icons.radio_button_unchecked), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
