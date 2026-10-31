import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/widgets/dd_button.dart';
import 'package:dry_devil/modules/bettercap/components/bettercap_panel/cubit/bettercap_state.dart';
import 'package:dry_devil/modules/bettercap/components/bettercap_panel/widgets/event_toolbar.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_event.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_event_filter.dart';

import '../views/bettercap_views_test_helpers.dart';

List<BettercapEvent> _events(int count) {
  return [
    for (var index = 0; index < count; index++)
      BettercapEvent(
        seq: index + 1,
        tag: 'sys.log',
        time: DateTime(2026, 10, 30, 12),
        rawJson: '{}',
      ),
  ];
}

void main() {
  group('BettercapEventToolbar', () {
    testWidgets('pinta los cinco filtros y el activo', (tester) async {
      setLcdViewport(tester);
      final taps = <BettercapEventFilter>[];

      await tester.pumpWidget(
        wrapView(
          BettercapEventToolbar(
            state: const BettercapState.initial(),
            onFilter: taps.add,
            onPause: () {},
            onResume: () {},
            onFollow: () {},
            onClear: () {},
            onLatest: () {},
            onOlder: () {},
          ),
        ),
      );
      await tester.pump();

      for (final filter in BettercapEventFilter.values) {
        expect(
          find.byKey(
            ValueKey<String>('bettercap-events-filter-${filter.name}'),
          ),
          findsOneWidget,
        );
      }

      final all = tester.widget<DdButton>(
        find.byKey(const ValueKey<String>('bettercap-events-filter-all')),
      );
      expect(all.selected, isTrue);

      await tester.tap(
        find.byKey(const ValueKey<String>('bettercap-events-filter-spoof')),
      );
      await tester.pump();

      expect(taps, [BettercapEventFilter.spoof]);
      expect(tester.takeException(), isNull);
    });

    testWidgets('alterna pausar y reanudar con el badge +N', (tester) async {
      setLcdViewport(tester);
      var pauses = 0;
      var resumes = 0;
      const paused = BettercapState.initial();
      final pausedState = paused.copyWith(paused: true, pendingEvents: 3);

      await tester.pumpWidget(
        wrapView(
          BettercapEventToolbar(
            state: pausedState,
            onFilter: (_) {},
            onPause: () => pauses++,
            onResume: () => resumes++,
            onFollow: () {},
            onClear: () {},
            onLatest: () {},
            onOlder: () {},
          ),
        ),
      );
      await tester.pump();

      expect(find.text('Reanudar +3'), findsOneWidget);

      await tester.tap(
        find.byKey(const ValueKey<String>('bettercap-events-pause')),
      );
      await tester.pump();

      expect(resumes, 1);
      expect(pauses, 0);
      expect(tester.takeException(), isNull);
    });

    testWidgets('con la vista activa muestra Pausar', (tester) async {
      setLcdViewport(tester);
      var pauses = 0;

      await tester.pumpWidget(
        wrapView(
          BettercapEventToolbar(
            state: const BettercapState.initial(),
            onFilter: (_) {},
            onPause: () => pauses++,
            onResume: () {},
            onFollow: () {},
            onClear: () {},
            onLatest: () {},
            onOlder: () {},
          ),
        ),
      );
      await tester.pump();

      expect(find.text('Pausar'), findsOneWidget);
      final pause = tester.widget<DdButton>(
        find.byKey(const ValueKey<String>('bettercap-events-pause')),
      );
      expect(pause.selected, isFalse);

      await tester.tap(
        find.byKey(const ValueKey<String>('bettercap-events-pause')),
      );
      await tester.pump();

      expect(pauses, 1);
      expect(tester.takeException(), isNull);
    });

    testWidgets('limpiar se deshabilita sin eventos', (tester) async {
      setLcdViewport(tester);

      await tester.pumpWidget(
        wrapView(
          BettercapEventToolbar(
            state: const BettercapState.initial(),
            onFilter: (_) {},
            onPause: () {},
            onResume: () {},
            onFollow: () {},
            onClear: () {},
            onLatest: () {},
            onOlder: () {},
          ),
        ),
      );
      await tester.pump();

      final clear = tester.widget<DdButton>(
        find.byKey(const ValueKey<String>('bettercap-events-clear')),
      );
      expect(clear.onPressed, isNull);
      expect(tester.takeException(), isNull);
    });

    testWidgets('limpiar, seguir e ir al final invocan sus callbacks', (
      tester,
    ) async {
      setLcdViewport(tester);
      var clears = 0;
      var follows = 0;
      var latest = 0;
      final state = const BettercapState.initial().copyWith(
        events: _events(2),
        receivedEvents: 2,
      );

      await tester.pumpWidget(
        wrapView(
          BettercapEventToolbar(
            state: state,
            onFilter: (_) {},
            onPause: () {},
            onResume: () {},
            onFollow: () => follows++,
            onClear: () => clears++,
            onLatest: () => latest++,
            onOlder: () {},
          ),
        ),
      );
      await tester.pump();

      final follow = tester.widget<DdButton>(
        find.byKey(const ValueKey<String>('bettercap-events-follow')),
      );
      expect(follow.selected, isTrue);

      await tester.tap(
        find.byKey(const ValueKey<String>('bettercap-events-clear')),
      );
      await tester.tap(
        find.byKey(const ValueKey<String>('bettercap-events-follow')),
      );
      await tester.tap(
        find.byKey(const ValueKey<String>('bettercap-events-latest')),
      );
      await tester.pump();

      expect(clears, 1);
      expect(follows, 1);
      expect(latest, 1);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Ver anteriores solo aparece si hay bloque anterior', (
      tester,
    ) async {
      setLcdViewport(tester);
      var older = 0;
      final state = const BettercapState.initial().copyWith(
        events: _events(130),
        receivedEvents: 130,
      );

      await tester.pumpWidget(
        wrapView(
          BettercapEventToolbar(
            state: state,
            onFilter: (_) {},
            onPause: () {},
            onResume: () {},
            onFollow: () {},
            onClear: () {},
            onLatest: () {},
            onOlder: () => older++,
          ),
        ),
      );
      await tester.pump();

      expect(find.text('Ver anteriores (10)'), findsOneWidget);

      await tester.tap(
        find.byKey(const ValueKey<String>('bettercap-events-older')),
      );
      await tester.pump();

      expect(older, 1);
      expect(tester.takeException(), isNull);
    });
  });
}
