import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/modules/bettercap/components/bettercap_panel/views/widgets/technique_card.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_technique.dart';

import '../views/bettercap_views_test_helpers.dart';

void main() {
  group('TechniqueCard', () {
    testWidgets('muestra etiqueta, descripción y resumen', (tester) async {
      setLcdViewport(tester);
      await tester.pumpWidget(
        wrapView(
          TechniqueCard(
            technique: BettercapTechnique.arpSpoof,
            selected: false,
            danger: true,
            summary: 'Full duplex sí · 1000 ms',
            onTap: () {},
          ),
        ),
      );
      await tester.pump();

      expect(find.text('ARP spoof'), findsOneWidget);
      expect(
        find.text(
          'Envenena ARP para situarse entre los objetivos y su gateway.',
        ),
        findsOneWidget,
      );
      expect(find.text('Full duplex sí · 1000 ms'), findsOneWidget);
      expect(find.byIcon(Icons.warning_amber_rounded), findsOneWidget);
      expect(find.byIcon(Icons.radio_button_unchecked), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('tocar invoca onTap y la selección dibuja el check', (
      tester,
    ) async {
      setLcdViewport(tester);
      var taps = 0;
      await tester.pumpWidget(
        wrapView(
          TechniqueCard(
            technique: BettercapTechnique.netSniff,
            selected: true,
            onTap: () => taps++,
          ),
        ),
      );
      await tester.pump();

      expect(find.byIcon(Icons.check_circle), findsOneWidget);

      await tester.tap(find.text('Sniff'));
      await tester.pump();

      expect(taps, 1);
      expect(tester.takeException(), isNull);
    });

    testWidgets('sin callback queda deshabilitada', (tester) async {
      setLcdViewport(tester);
      await tester.pumpWidget(
        wrapView(
          const TechniqueCard(
            technique: BettercapTechnique.dnsSpoof,
            selected: false,
            onTap: null,
          ),
        ),
      );
      await tester.pump();

      await tester.tap(find.text('DNS spoof'));
      await tester.pump();

      expect(tester.takeException(), isNull);
    });
  });
}
