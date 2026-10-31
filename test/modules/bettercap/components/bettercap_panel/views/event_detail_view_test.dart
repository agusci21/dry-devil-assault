import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/widgets/dd_text.dart';
import 'package:dry_devil/modules/bettercap/components/bettercap_panel/views/event_detail_view.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_constants.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_event.dart';

import 'bettercap_views_test_helpers.dart';

BettercapViewHarness _harness() {
  final harness = BettercapViewHarness();
  addTearDown(harness.dispose);
  return harness;
}

void main() {
  group('BettercapEventDetailView', () {
    testWidgets('muestra el detalle y recorta el JSON a 4096', (tester) async {
      setLcdViewport(tester);
      final harness = _harness();
      final event = BettercapEvent(
        seq: 12,
        tag: 'sys.log',
        time: DateTime(2026, 10, 30, 12, 1, 2, 113),
        rawJson: 'z' * 5000,
        truncated: true,
        malformed: true,
      );

      await tester.pumpWidget(
        wrapView(
          BettercapEventDetailView(
            cubit: harness.cubit,
            event: event,
            onBack: () {},
          ),
        ),
      );
      await tester.pump();

      expect(
        find.byKey(const ValueKey<String>('bettercap-event-detail-12')),
        findsOneWidget,
      );
      expect(find.text('Evento #12'), findsOneWidget);
      expect(find.text('sys.log'), findsWidgets);
      expect(find.text('12:01:02.113'), findsWidgets);
      expect(find.text('Sí'), findsNWidgets(2));
      expect(find.textContaining('Evento no JSON'), findsOneWidget);
      expect(find.textContaining('4096 caracteres'), findsOneWidget);

      final json = tester.widget<DdText>(
        find.byKey(const ValueKey<String>('bettercap-event-detail-json')),
      );
      expect(json.text.length, BettercapConstants.eventDetailMax);
      expect(json.text.endsWith(BettercapConstants.truncatedSuffix), isTrue);
      expect(tester.takeException(), isNull);
    });

    testWidgets('un evento normal indica que no está truncado ni malformado', (
      tester,
    ) async {
      setLcdViewport(tester);
      final harness = _harness();
      const event = BettercapEvent(
        seq: 3,
        tag: 'endpoint.new',
        time: null,
        rawJson: '{"mac":"aa:bb:cc:dd:ee:01"}',
      );

      await tester.pumpWidget(
        wrapView(
          BettercapEventDetailView(
            cubit: harness.cubit,
            event: event,
            onBack: () {},
          ),
        ),
      );
      await tester.pump();

      expect(find.text('No'), findsNWidgets(2));
      expect(find.textContaining('Evento no JSON'), findsNothing);
      expect(find.textContaining('4096 caracteres'), findsNothing);
      expect(find.text(BettercapEvent.fallbackTimeLabel), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('el botón volver llama a onBack', (tester) async {
      setLcdViewport(tester);
      final harness = _harness();
      const event = BettercapEvent(
        seq: 5,
        tag: 'sys.log',
        time: null,
        rawJson: '{}',
      );
      var backs = 0;

      await tester.pumpWidget(
        wrapView(
          BettercapEventDetailView(
            cubit: harness.cubit,
            event: event,
            onBack: () => backs++,
          ),
        ),
      );
      await tester.pump();

      await tester.tap(
        find.byKey(const ValueKey<String>('bettercap-event-detail-back')),
      );
      await tester.pump();

      expect(backs, 1);
      expect(tester.takeException(), isNull);
    });
  });
}
