import 'package:dry_devil/integrations/bettercap/i_bettercap_api_client.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_engine_notice.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_engine_phase.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_event.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_technique.dart';
import 'package:dry_devil/modules/bettercap/repositories/bettercap_engine/query/start_plan_query.dart';
import 'package:flutter_test/flutter_test.dart';

import '../entities/bettercap_fixtures.dart';
import 'bettercap_engine_repository_test_helpers.dart';
import 'bettercap_engine_test_fakes.dart';

FakeEventChannelFactory _failingChannels() {
  return FakeEventChannelFactory(connectError: StateError('ws down'));
}

Map<String, Object?> _frame(String tag) {
  return <String, Object?>{'tag': tag, 'time': '2026-10-30T12:00:00Z'};
}

void main() {
  test(
    'un fallo al conectar emite EventsDisconnected y programa reintento',
    () async {
      final factory = _failingChannels();
      final h = EngineRepoHarness(eventChannelFactory: factory.call);
      addTearDown(h.dispose);
      final notices = <BettercapEngineNotice>[];
      final sub = h.repo.notices.listen(notices.add);
      addTearDown(sub.cancel);

      final result = await h.start();
      await pumpEventQueue();

      expect(result.isSuccess, isTrue);
      expect(factory.channels, hasLength(1));
      expect(factory.last.connectCalls, 1);
      expect(notices.whereType<BettercapEventsDisconnected>(), hasLength(1));
      expect(notices.whereType<BettercapEventsConnected>(), isEmpty);
      expect(h.timers.timers.single.duration, const Duration(seconds: 1));
    },
  );

  test('reintenta 1s y 2s y luego pasa a polling con una lista', () async {
    final factory = _failingChannels();
    final h = EngineRepoHarness(eventChannelFactory: factory.call);
    addTearDown(h.dispose);
    final notices = <BettercapEngineNotice>[];
    final events = <BettercapEvent>[];
    final noticeSub = h.repo.notices.listen(notices.add);
    final eventSub = h.repo.events.listen(events.add);
    addTearDown(noticeSub.cancel);
    addTearDown(eventSub.cancel);
    h.api.getResults['../events?n=100'] = BettercapApiOk(<Object?>[
      _frame('poll.list'),
    ]);

    await h.start();
    await pumpEventQueue();
    h.timers.timers.single.fire();
    await pumpEventQueue();

    expect(h.timers.timers, hasLength(2));
    expect(h.timers.timers.first.duration, const Duration(seconds: 1));
    expect(h.timers.timers.last.duration, const Duration(seconds: 2));

    h.timers.timers.last.fire();
    await pumpEventQueue(times: 30);

    expect(factory.channels, hasLength(3));
    expect(notices.whereType<BettercapDegraded>(), hasLength(1));
    expect(events.map((event) => event.tag), contains('poll.list'));
  });

  test('el polling acepta un mapa con events', () async {
    final factory = _failingChannels();
    final h = EngineRepoHarness(eventChannelFactory: factory.call);
    addTearDown(h.dispose);
    final events = <BettercapEvent>[];
    final sub = h.repo.events.listen(events.add);
    addTearDown(sub.cancel);
    h.api.getResults['../events?n=100'] = BettercapApiOk(<String, Object?>{
      'events': <Object?>[_frame('poll.map')],
    });

    await h.start();
    await pumpEventQueue();
    h.timers.timers.single.fire();
    await pumpEventQueue();
    h.timers.timers.last.fire();
    await pumpEventQueue(times: 30);

    expect(events.map((event) => event.tag), contains('poll.map'));
  });

  test('un error de polling se ignora', () async {
    final factory = _failingChannels();
    final h = EngineRepoHarness(eventChannelFactory: factory.call);
    addTearDown(h.dispose);
    final notices = <BettercapEngineNotice>[];
    final events = <BettercapEvent>[];
    final noticeSub = h.repo.notices.listen(notices.add);
    final eventSub = h.repo.events.listen(events.add);
    addTearDown(noticeSub.cancel);
    addTearDown(eventSub.cancel);
    h.api.getResults['../events?n=100'] = const BettercapApiError(
      BettercapApiErrorKind.connection,
    );

    await h.start();
    await pumpEventQueue();
    h.timers.timers.single.fire();
    await pumpEventQueue();
    h.timers.timers.last.fire();
    await pumpEventQueue(times: 30);

    expect(notices.whereType<BettercapDegraded>(), hasLength(1));
    expect(events, isEmpty);
  });

  test('el timer periódico sigue consultando eventos', () async {
    final factory = _failingChannels();
    final h = EngineRepoHarness(eventChannelFactory: factory.call);
    addTearDown(h.dispose);
    h.api.getResults['../events?n=100'] = BettercapApiOk(<Object?>[
      _frame('poll.periodic'),
    ]);
    final events = <BettercapEvent>[];
    final sub = h.repo.events.listen(events.add);
    addTearDown(sub.cancel);

    await h.start();
    await pumpEventQueue();
    h.timers.timers.single.fire();
    await pumpEventQueue();
    h.timers.timers.last.fire();
    await pumpEventQueue(times: 30);

    h.api.getPaths.clear();
    h.timers.timers.last.fire();
    await pumpEventQueue(times: 30);

    expect(
      h.api.getPaths.where((path) => path == '../events?n=100').length,
      greaterThanOrEqualTo(1),
    );
  });

  test('tras reconectar emite Connected y el aviso de gap', () async {
    final h = EngineRepoHarness();
    addTearDown(h.dispose);
    final notices = <BettercapEngineNotice>[];
    final sub = h.repo.notices.listen(notices.add);
    addTearDown(sub.cancel);

    await h.start();
    await pumpEventQueue();
    expect(notices.whereType<BettercapEventsConnected>(), hasLength(1));

    h.channels.last.fail();
    await pumpEventQueue();
    expect(notices.whereType<BettercapEventsDisconnected>(), hasLength(1));
    expect(h.timers.timers.single.duration, const Duration(seconds: 1));

    h.timers.timers.single.fire();
    await pumpEventQueue();

    expect(h.channels.channels, hasLength(2));
    expect(notices.whereType<BettercapEventsConnected>(), hasLength(2));
    expect(notices.whereType<BettercapEventsGap>(), hasLength(1));
  });

  test('un cierre ordenado del canal también desconecta', () async {
    final h = EngineRepoHarness();
    addTearDown(h.dispose);
    final notices = <BettercapEngineNotice>[];
    final sub = h.repo.notices.listen(notices.add);
    addTearDown(sub.cancel);

    await h.start();
    await pumpEventQueue();
    h.channels.last.finish();
    await pumpEventQueue();

    expect(notices.whereType<BettercapEventsDisconnected>(), hasLength(1));
    expect(h.timers.timers.single.duration, const Duration(seconds: 1));
  });

  test('deduplica frames y mantiene la ventana FIFO', () async {
    final h = EngineRepoHarness();
    addTearDown(h.dispose);
    final events = <BettercapEvent>[];
    final sub = h.repo.events.listen(events.add);
    addTearDown(sub.cancel);

    await h.start();
    await pumpEventQueue();
    final last = '{"tag":"masivo-509","time":"2026-10-30T12:00:00Z"}';
    for (var index = 0; index < 510; index++) {
      h.channels.last.emit(
        '{"tag":"masivo-$index","time":"2026-10-30T12:00:00Z"}',
      );
    }
    h.channels.last.emit(last);
    await pumpEventQueue(times: 30);

    expect(events, hasLength(510));
    expect(events.last.tag, 'masivo-509');
  });

  test('un frame malformado se ingesta como evento desconocido', () async {
    final h = EngineRepoHarness();
    addTearDown(h.dispose);
    final events = <BettercapEvent>[];
    final sub = h.repo.events.listen(events.add);
    addTearDown(sub.cancel);

    await h.start();
    await pumpEventQueue();
    h.channels.last.emit('no es json');
    await pumpEventQueue();

    expect(events, hasLength(1));
    expect(events.single.malformed, isTrue);
    expect(events.single.displayTag, 'desconocido');
  });

  test(
    'la salida del proceso con plan activo lo registra como engineLost',
    () async {
      final h = EngineRepoHarness();
      addTearDown(h.dispose);
      final notices = <BettercapEngineNotice>[];
      final sub = h.repo.notices.listen(notices.add);
      addTearDown(sub.cancel);
      final plan = testPlan(techniques: const {BettercapTechnique.arpSpoof});
      await h.start();
      await h.repo.startPlan(StartBettercapPlanQuery(plan));

      h.handle.finish(0);
      await pumpEventQueue(times: 30);

      expect(notices.whereType<BettercapProcessExited>().single.code, 0);
      expect(h.recorder.runs.single.reason, BettercapStopReason.engineLost);
      expect(h.repo.engine, isNull);
    },
  );

  test('dispose detiene también el polling', () async {
    final factory = _failingChannels();
    final h = EngineRepoHarness(eventChannelFactory: factory.call);
    addTearDown(h.dispose);

    await h.start();
    await pumpEventQueue();
    h.timers.timers.single.fire();
    await pumpEventQueue();
    h.timers.timers.last.fire();
    await pumpEventQueue(times: 30);

    await h.repo.dispose();

    expect(h.api.closed, isTrue);
    expect(h.repo.engine, isNull);
  });
}
