import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/modules/bettercap/components/bettercap_panel/widgets/restore_banner.dart';

import '../views/bettercap_views_test_helpers.dart';

void main() {
  group('BettercapRestoreBanner', () {
    testWidgets('muestra el mensaje y ofrece reintentar', (tester) async {
      setLcdViewport(tester);
      var retries = 0;

      await tester.pumpWidget(
        wrapView(
          BettercapRestoreBanner(
            message: 'No se pudo confirmar la restauración ARP',
            onRetry: () => retries++,
          ),
        ),
      );
      await tester.pump();

      expect(
        find.byKey(const ValueKey<String>('bettercap-restore-banner')),
        findsOneWidget,
      );
      expect(
        find.text('No se pudo confirmar la restauración ARP'),
        findsOneWidget,
      );

      await tester.tap(
        find.byKey(const ValueKey<String>('bettercap-restore-retry')),
      );
      await tester.pump();

      expect(retries, 1);
      expect(tester.takeException(), isNull);
    });

    testWidgets('omite el botón si no hay reintento', (tester) async {
      setLcdViewport(tester);

      await tester.pumpWidget(
        wrapView(
          const BettercapRestoreBanner(message: 'Restauración pendiente'),
        ),
      );
      await tester.pump();

      expect(find.text('Restauración pendiente'), findsOneWidget);
      expect(
        find.byKey(const ValueKey<String>('bettercap-restore-retry')),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
    });
  });
}
