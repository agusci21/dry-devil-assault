import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/widgets/dd_button.dart';
import 'package:dry_devil/modules/bettercap/components/bettercap_panel/views/events_view.dart';
import 'package:dry_devil/modules/bettercap/components/bettercap_panel/widgets/event_line.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_constants.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_event.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_event_filter.dart';

import 'bettercap_views_test_helpers.dart';

BettercapViewHarness _harness() {
  final harness = BettercapViewHarness();
  addTearDown(harness.dispose);
  return harness;
}

BettercapEvent _event(
  int seq, {
  String tag = 'sys.log',
  String rawJson = '{"level":3}',
  DateTime? time,
  bool malformed = false,
}) {
  return BettercapEvent(
    seq: seq,
    tag: tag,
    time: time ?? DateTime(2026, 10, 30, 12, 1, 2, 113),
    rawJson: rawJson,
    malformed: malformed,
  );
}

List<BettercapEvent> _events(int count) {
  return [
    for (var index = 0; index < count; index++)
      _event(index + 1, rawJson: '{"n":$index}'),
  ];
}

/// Publica [events] y deja correr el batching del cubit.
Future<void> _publish(
  WidgetTester tester,
  BettercapViewHarness harness,
  List<BettercapEvent> events,
) async {
  harness.publishEvents(events);
  await tester.pump();
  await tester.pump(
    BettercapConstants.eventBatchInterval + const Duration(milliseconds: 50),
  );
}

Iterable<int> _renderedSeqs(WidgetTester tester) {
  return tester
      .widgetList<EventLine>(find.byType(EventLine))
      .map((line) => line.event.seq);
}

void main() {
  group('BettercapEventsView', () {
    testWidgets('renderiza en orden, con formato de línea y ANSI escapado', (
      tester,
    ) async {
      setLcdViewport(tester);
      final harness = _harness();
      await harness.startWithEvents(const []);

      await tester.pumpWidget(
        wrapView(BettercapEventsView(cubit: harness.cubit)),
      );
      await tester.pump();

      await _publish(tester, harness, [
        _event(1, tag: 'sys.log', rawJson: '{"level":3}'),
        _event(2, tag: 'endpoint.new', rawJson: '{"mac":"\x1b[31mb8:27"}'),
      ]);

      expect(find.byType(EventLine), findsNWidgets(2));
      expect(_renderedSeqs(tester), [1, 2]);
      expect(find.text('12:01:02.113 sys.log {"level":3}'), findsOneWidget);
      expect(find.textContaining(r'\u001b[31m'), findsOneWidget);
      expect(find.textContaining('\x1b[31m'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('tocar una línea selecciona el evento y abre el detalle', (
      tester,
    ) async {
      setLcdViewport(tester);
      final harness = _harness();
      await harness.startWithEvents(const []);
      BettercapEvent? opened;

      await tester.pumpWidget(
        wrapView(
          BettercapEventsView(
            cubit: harness.cubit,
            onOpenDetail: (event) => opened = event,
          ),
        ),
      );
      await tester.pump();
      await _publish(tester, harness, [_event(7)]);

      await tester.tap(find.byKey(const ValueKey<String>('bettercap-event-7')));
      await tester.pump();

      expect(opened?.seq, 7);
      expect(harness.cubit.state.selectedEvent?.seq, 7);
      expect(find.text('12:01:02.113 sys.log {"level":3}'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Ver anteriores aparece con N y navega la ventana', (
      tester,
    ) async {
      setLcdViewport(tester);
      final harness = _harness();
      await harness.startWithEvents(const []);

      await tester.pumpWidget(
        wrapView(BettercapEventsView(cubit: harness.cubit)),
      );
      await tester.pump();
      await _publish(tester, harness, _events(200));

      expect(find.byType(EventLine), findsNWidgets(120));
      expect(find.text('Ver anteriores (80)'), findsOneWidget);
      expect(
        find.byKey(const ValueKey<String>('bettercap-event-200')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey<String>('bettercap-event-1')),
        findsNothing,
      );

      await tester.tap(
        find.byKey(const ValueKey<String>('bettercap-events-older')),
      );
      await tester.pump();

      expect(find.textContaining('Ver anteriores'), findsNothing);
      expect(
        find.byKey(const ValueKey<String>('bettercap-event-1')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey<String>('bettercap-event-120')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey<String>('bettercap-event-200')),
        findsNothing,
      );

      await tester.tap(
        find.byKey(const ValueKey<String>('bettercap-events-latest')),
      );
      await tester.pump();

      expect(find.text('Ver anteriores (80)'), findsOneWidget);
      expect(
        find.byKey(const ValueKey<String>('bettercap-event-200')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('los filtros cambian la lista sin alterar el buffer', (
      tester,
    ) async {
      setLcdViewport(tester);
      final harness = _harness();
      await harness.startWithEvents(const []);

      await tester.pumpWidget(
        wrapView(BettercapEventsView(cubit: harness.cubit)),
      );
      await tester.pump();
      await _publish(tester, harness, [
        _event(1, tag: 'endpoint.new'),
        _event(2, tag: 'net.sniff.dns'),
        _event(3, tag: 'sys.log'),
      ]);

      expect(find.byType(EventLine), findsNWidgets(3));

      await tester.tap(
        find.byKey(const ValueKey<String>('bettercap-events-filter-hosts')),
      );
      await tester.pump();

      expect(_renderedSeqs(tester), [1]);
      expect(find.text('Filtro: Hosts'), findsOneWidget);
      expect(harness.cubit.state.events, hasLength(3));

      await tester.tap(
        find.byKey(const ValueKey<String>('bettercap-events-filter-traffic')),
      );
      await tester.pump();

      expect(_renderedSeqs(tester), [2]);

      await tester.tap(
        find.byKey(const ValueKey<String>('bettercap-events-filter-all')),
      );
      await tester.pump();

      expect(_renderedSeqs(tester), [1, 2, 3]);
      expect(tester.takeException(), isNull);
    });

    testWidgets('pausa muestra +N y reanudar publica los pendientes', (
      tester,
    ) async {
      setLcdViewport(tester);
      final harness = _harness();
      await harness.startWithEvents(const []);

      await tester.pumpWidget(
        wrapView(BettercapEventsView(cubit: harness.cubit)),
      );
      await tester.pump();
      await _publish(tester, harness, [_event(1)]);

      await tester.tap(
        find.byKey(const ValueKey<String>('bettercap-events-pause')),
      );
      await tester.pump();

      expect(harness.cubit.state.paused, isTrue);
      expect(find.text('Reanudar'), findsOneWidget);

      await _publish(tester, harness, [_event(2), _event(3)]);

      expect(find.text('Reanudar +2'), findsOneWidget);
      expect(find.byType(EventLine), findsOneWidget);
      expect(find.textContaining('Pausados 2'), findsOneWidget);

      await tester.tap(
        find.byKey(const ValueKey<String>('bettercap-events-pause')),
      );
      await tester.pump();

      expect(harness.cubit.state.paused, isFalse);
      expect(harness.cubit.state.pendingEvents, 0);
      expect(_renderedSeqs(tester), [1, 2, 3]);
      expect(find.text('Pausar'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('limpiar vacía la lista y reinicia los contadores', (
      tester,
    ) async {
      setLcdViewport(tester);
      final harness = _harness();
      await harness.startWithEvents(const []);

      await tester.pumpWidget(
        wrapView(BettercapEventsView(cubit: harness.cubit)),
      );
      await tester.pump();
      await _publish(tester, harness, [_event(1), _event(2)]);

      await tester.tap(
        find.byKey(const ValueKey<String>('bettercap-events-clear')),
      );
      await tester.pump();

      expect(find.byType(EventLine), findsNothing);
      expect(find.text('Sin eventos todavía'), findsOneWidget);
      expect(find.textContaining('Recibidos 0'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('auto-seguir vuelve al bloque más reciente', (tester) async {
      setLcdViewport(tester);
      final harness = _harness();
      await harness.startWithEvents(const []);

      await tester.pumpWidget(
        wrapView(BettercapEventsView(cubit: harness.cubit)),
      );
      await tester.pump();
      await _publish(tester, harness, _events(200));

      await tester.tap(
        find.byKey(const ValueKey<String>('bettercap-events-older')),
      );
      await tester.pump();

      final follow = tester.widget<DdButton>(
        find.byKey(const ValueKey<String>('bettercap-events-follow')),
      );
      expect(follow.selected, isFalse);
      expect(harness.cubit.state.follow, isFalse);

      await tester.tap(
        find.byKey(const ValueKey<String>('bettercap-events-follow')),
      );
      await tester.pump();

      expect(harness.cubit.state.follow, isTrue);
      expect(harness.cubit.state.visibleFrom, 0);
      expect(
        find.byKey(const ValueKey<String>('bettercap-event-200')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('sin eventos muestra el estado vacío', (tester) async {
      setLcdViewport(tester);
      final harness = _harness();
      await harness.startWithEvents(const []);

      await tester.pumpWidget(
        wrapView(BettercapEventsView(cubit: harness.cubit)),
      );
      await tester.pump();

      expect(find.text('Sin eventos todavía'), findsOneWidget);
      expect(
        find.text('Los eventos aparecerán cuando el motor los reciba'),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey<String>('bettercap-events-list')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('sin eventos y con filtro activo explica el filtro', (
      tester,
    ) async {
      setLcdViewport(tester);
      final harness = _harness();
      await harness.startWithEvents(const []);
      harness.cubit.setEventFilter(BettercapEventFilter.hosts);

      await tester.pumpWidget(
        wrapView(BettercapEventsView(cubit: harness.cubit)),
      );
      await tester.pump();

      expect(find.text('No hay eventos para el filtro Hosts'), findsOneWidget);
      expect(find.text('Filtro: Hosts'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('con el motor detenido conserva el último buffer', (
      tester,
    ) async {
      setLcdViewport(tester);
      final harness = _harness();
      await harness.startWithEvents(const []);

      await tester.pumpWidget(
        wrapView(BettercapEventsView(cubit: harness.cubit)),
      );
      await tester.pump();
      await _publish(tester, harness, [_event(4)]);

      await harness.cubit.stopEngine();
      await tester.pump();

      expect(find.text('Motor detenido'), findsOneWidget);
      expect(
        find.byKey(const ValueKey<String>('bettercap-event-4')),
        findsOneWidget,
      );
      expect(find.text('Sin eventos todavía'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('600 eventos dejan 120 líneas y contadores correctos', (
      tester,
    ) async {
      setLcdViewport(tester);
      final harness = _harness();
      final events = _events(599)..add(_event(600, malformed: true));
      await harness.startWithEvents(const []);

      await tester.pumpWidget(
        wrapView(BettercapEventsView(cubit: harness.cubit)),
      );
      await tester.pump();
      await _publish(tester, harness, events);

      expect(find.byType(EventLine), findsNWidgets(120));
      expect(_renderedSeqs(tester).first, 481);
      expect(_renderedSeqs(tester).last, 600);
      expect(find.textContaining('Recibidos 600'), findsOneWidget);
      expect(find.textContaining('Descartados 100'), findsOneWidget);
      expect(find.textContaining('Malformados 1'), findsOneWidget);
      expect(find.textContaining('baja verbose'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
