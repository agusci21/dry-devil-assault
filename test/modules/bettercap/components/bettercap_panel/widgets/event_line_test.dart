import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';
import 'package:dry_devil/modules/bettercap/components/bettercap_panel/widgets/event_line.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_event.dart';

import '../views/bettercap_views_test_helpers.dart';

void main() {
  group('EventLine', () {
    testWidgets('muestra la línea cruda con ANSI escapado y altura táctil', (
      tester,
    ) async {
      setLcdViewport(tester);
      var taps = 0;
      final event = BettercapEvent(
        seq: 1,
        tag: 'sys.log',
        time: DateTime(2026, 10, 30, 12, 1, 2, 113),
        rawJson: '{"msg":"\x1b[31mrojo\x1b[0m"}',
      );

      await tester.pumpWidget(
        wrapView(
          EventLine(
            key: const ValueKey<String>('bettercap-event-1'),
            event: event,
            onTap: () => taps++,
          ),
        ),
      );
      await tester.pump();

      expect(
        find.text('12:01:02.113 sys.log {"msg":"\\u001b[31mrojo\\u001b[0m"}'),
        findsOneWidget,
      );
      final text = tester.widget<DdText>(find.byType(DdText));
      expect(text.maxLines, 2);
      expect(
        tester.getSize(find.byType(EventLine)).height,
        greaterThanOrEqualTo(40),
      );

      await tester.tap(find.byKey(const ValueKey<String>('bettercap-event-1')));
      await tester.pump();

      expect(taps, 1);
      expect(tester.takeException(), isNull);
    });

    testWidgets('un evento malformado usa el color de aviso', (tester) async {
      setLcdViewport(tester);
      const event = BettercapEvent(
        seq: 2,
        tag: '',
        time: null,
        rawJson: 'no-es-json',
        malformed: true,
      );

      await tester.pumpWidget(wrapView(EventLine(event: event, onTap: () {})));
      await tester.pump();

      expect(find.text('--:--:--.--- desconocido no-es-json'), findsOneWidget);
      final text = tester.widget<DdText>(find.byType(DdText));
      expect(text.color, AppColors.warning);
      expect(tester.takeException(), isNull);
    });

    testWidgets('marca visualmente la línea seleccionada', (tester) async {
      setLcdViewport(tester);
      const event = BettercapEvent(
        seq: 3,
        tag: 'sys.log',
        time: null,
        rawJson: '{}',
      );

      await tester.pumpWidget(
        wrapView(EventLine(event: event, onTap: () {}, selected: true)),
      );
      await tester.pump();

      final semantics = tester.widget<Semantics>(
        find
            .descendant(
              of: find.byType(EventLine),
              matching: find.byType(Semantics),
            )
            .first,
      );
      expect(semantics.properties.selected, isTrue);
      expect(tester.takeException(), isNull);
    });
  });
}
