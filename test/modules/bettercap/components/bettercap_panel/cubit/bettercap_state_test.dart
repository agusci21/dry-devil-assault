import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/bettercap/components/bettercap_panel/cubit/bettercap_state.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_constants.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_engine_phase.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_event.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_event_filter.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_execution.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_host.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_interface.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_plan_draft.dart';

import 'bettercap_cubit_test_fakes.dart';

const BettercapInterface _eth0 = BettercapInterface(
  name: 'eth0',
  ipv4: '192.168.1.10',
  prefixLength: 24,
  mac: 'b8:27:eb:12:34:56',
  isDefault: true,
);

const BettercapInterface _wlan0 = BettercapInterface(
  name: 'wlan0',
  ipv4: '192.168.1.11',
  prefixLength: 24,
  mac: 'b8:27:eb:12:34:57',
);

BettercapHost _host(String mac, {String? ipv4}) =>
    BettercapHost(mac: mac, ipv4: ipv4);

BettercapEvent _event(int seq, {String tag = 'endpoint.new'}) => BettercapEvent(
  seq: seq,
  tag: tag,
  time: DateTime(2026, 10, 30, 12),
  rawJson: '{}',
);

List<BettercapEvent> _events(int count, {String tag = 'endpoint.new'}) => [
  for (var index = 0; index < count; index++) _event(index, tag: tag),
];

void main() {
  group('defaults', () {
    test('initial state exposes safe defaults', () {
      const state = BettercapState.initial();

      expect(state.view, BettercapView.session);
      expect(state.enginePhase, BettercapEnginePhase.stopped);
      expect(state.planPhase, BettercapPlanPhase.idle);
      expect(state.engine, isNull);
      expect(state.error, isNull);
      expect(state.interfaces, isEmpty);
      expect(state.selectedInterface, isNull);
      expect(state.hosts, isEmpty);
      expect(state.hostsRevision, 0);
      expect(state.hostsLoading, isFalse);
      expect(state.hostsError, isNull);
      expect(state.targetMacs, isEmpty);
      expect(state.allTargets, isTrue);
      expect(state.events, isEmpty);
      expect(state.receivedEvents, 0);
      expect(state.tagCounts, isEmpty);
      expect(state.eventsRevision, 0);
      expect(state.visibleFrom, 0);
      expect(state.droppedEvents, 0);
      expect(state.malformedEvents, 0);
      expect(state.paused, isFalse);
      expect(state.follow, isTrue);
      expect(state.filter, BettercapEventFilter.all);
      expect(state.draft, const BettercapPlanDraft());
      expect(state.plan, isNull);
      expect(state.validationErrors, isEmpty);
      expect(state.execution, isNull);
      expect(state.history, isEmpty);
      expect(state.exportEnabled, isFalse);
      expect(state.restoreWarning, isNull);
      expect(state.pendingEvents, 0);
      expect(state.elapsedSeconds, 0);
      expect(state.busy, isFalse);
      expect(state.initialized, isFalse);
      expect(state.selectedEvent, isNull);
      expect(state.notice, isNull);

      expect(state.targetHosts, isEmpty);
      expect(state.targetCount, 0);
      expect(state.allTargetHosts, isEmpty);
      expect(state.effectiveTargetMacs, isEmpty);
      expect(state.effectiveTargetHosts, isEmpty);
      expect(state.effectiveTargetCount, 0);
      expect(state.selectsAllTargets, isTrue);
      expect(state.visibleEvents, isEmpty);
      expect(state.olderEventsCount, 0);
      expect(state.isEngineReady, isFalse);
      expect(state.planTotalSeconds, 300);
      expect(state.remainingSeconds, 300);
    });
  });

  group('effectiveInterface', () {
    test('prefers selection, then default, then first, then draft', () {
      final draftOnly = const BettercapState.initial().copyWith(
        draft: const BettercapPlanDraft(interfaceName: 'wlan9'),
      );
      expect(draftOnly.effectiveInterface, 'wlan9');

      final emptyDraft = const BettercapState.initial().copyWith(
        draft: const BettercapPlanDraft(interfaceName: '  '),
      );
      expect(emptyDraft.effectiveInterface, isNull);

      final fromDefault = const BettercapState.initial().copyWith(
        interfaces: const [_wlan0, _eth0],
      );
      expect(fromDefault.effectiveInterface, 'eth0');

      final fromFirst = const BettercapState.initial().copyWith(
        interfaces: const [_wlan0],
      );
      expect(fromFirst.effectiveInterface, 'wlan0');

      final fromSelection = fromDefault.copyWith(selectedInterface: 'wlan0');
      expect(fromSelection.effectiveInterface, 'wlan0');

      final emptySelection = fromDefault.copyWith(selectedInterface: '');
      expect(emptySelection.effectiveInterface, 'eth0');
    });
  });

  group('hosts', () {
    test('targetHosts keeps list order and targetCount uses the set', () {
      final hosts = [
        _host('aa:bb:cc:dd:ee:01', ipv4: '192.168.1.20'),
        _host('aa:bb:cc:dd:ee:02', ipv4: '192.168.1.21'),
        _host('aa:bb:cc:dd:ee:03', ipv4: '192.168.1.22'),
      ];
      final state = const BettercapState.initial().copyWith(
        hosts: hosts,
        targetMacs: {'aa:bb:cc:dd:ee:03', 'aa:bb:cc:dd:ee:01'},
      );

      expect(state.targetCount, 2);
      expect(
        [for (final host in state.targetHosts) host.mac],
        ['aa:bb:cc:dd:ee:01', 'aa:bb:cc:dd:ee:03'],
      );
    });

    test('allTargetHosts filtra sin IPv4 y ordena; effective* usa todos', () {
      final hosts = [
        _host('aa:bb:cc:dd:ee:04', ipv4: '192.168.1.30'),
        _host('aa:bb:cc:dd:ee:03'),
        _host('aa:bb:cc:dd:ee:02', ipv4: '192.168.1.20'),
        _host('aa:bb:cc:dd:ee:01', ipv4: '  '),
      ];
      final state = const BettercapState.initial().copyWith(hosts: hosts);

      expect(
        [for (final host in state.allTargetHosts) host.mac],
        ['aa:bb:cc:dd:ee:02', 'aa:bb:cc:dd:ee:04'],
      );
      expect(state.effectiveTargetMacs, {
        'aa:bb:cc:dd:ee:02',
        'aa:bb:cc:dd:ee:04',
      });
      expect(state.effectiveTargetHosts, state.allTargetHosts);
      expect(state.effectiveTargetCount, 2);
      expect(state.selectsAllTargets, isTrue);
      expect(state.targetMacs, isEmpty);
    });

    test('con selección explícita effective* respeta targetMacs', () {
      final hosts = [
        _host('aa:bb:cc:dd:ee:01', ipv4: '192.168.1.20'),
        _host('aa:bb:cc:dd:ee:02', ipv4: '192.168.1.21'),
      ];
      final state = const BettercapState.initial().copyWith(
        hosts: hosts,
        allTargets: false,
        targetMacs: {'aa:bb:cc:dd:ee:02'},
      );

      expect(state.effectiveTargetMacs, {'aa:bb:cc:dd:ee:02'});
      expect(
        [for (final host in state.effectiveTargetHosts) host.mac],
        ['aa:bb:cc:dd:ee:02'],
      );
      expect(state.effectiveTargetCount, 1);
      expect(state.selectsAllTargets, isFalse);
    });
  });

  group('events window', () {
    test('visibleEvents shows the last 120 while olderEventsCount counts', () {
      final events = _events(130);
      final state = const BettercapState.initial().copyWith(events: events);

      expect(state.visibleEvents.length, 120);
      expect(state.visibleEvents.first.seq, 10);
      expect(state.visibleEvents.last.seq, 129);
      expect(state.olderEventsCount, 10);

      final scrolled = state.copyWith(visibleFrom: 10);
      expect(scrolled.visibleEvents.length, 120);
      expect(scrolled.visibleEvents.first.seq, 0);
      expect(scrolled.visibleEvents.last.seq, 119);
      expect(scrolled.olderEventsCount, 0);

      final past = state.copyWith(visibleFrom: 999);
      expect(past.visibleEvents, isEmpty);
      expect(past.olderEventsCount, 0);
    });

    test('filter narrows the window before applying visibleFrom', () {
      final events = [
        for (var index = 0; index < 260; index++)
          _event(
            index,
            tag: index.isEven ? 'endpoint.new' : 'net.sniff.packet',
          ),
      ];
      final state = const BettercapState.initial().copyWith(events: events);

      final all = state.copyWith(visibleFrom: 0);
      expect(all.visibleEvents.length, 120);
      expect(all.visibleEvents.first.seq, 140);
      expect(all.olderEventsCount, 140);

      final hosts = state.copyWith(filter: BettercapEventFilter.hosts);
      expect(hosts.visibleEvents.length, 120);
      expect(hosts.visibleEvents.first.seq, 20);
      expect(
        hosts.visibleEvents.every((event) => event.tag.startsWith('endpoint.')),
        isTrue,
      );
      expect(hosts.olderEventsCount, 10);
    });
  });

  group('plan timing', () {
    test('remainingSeconds uses plan, then draft, and never goes negative', () {
      final draft = const BettercapState.initial().copyWith(
        draft: const BettercapPlanDraft(durationMinutes: 2),
        elapsedSeconds: 30,
      );
      expect(draft.planTotalSeconds, 120);
      expect(draft.remainingSeconds, 90);

      final plan = buildBettercapPlan(durationMinutes: 10);
      final withPlan = draft.copyWith(plan: plan);
      expect(withPlan.planTotalSeconds, 600);
      expect(withPlan.remainingSeconds, 570);

      final elapsed = withPlan.copyWith(elapsedSeconds: 900);
      expect(elapsed.remainingSeconds, 0);
    });

    test('timeLabel and planLabel format the header metrics', () {
      const initial = BettercapState.initial();
      expect(initial.timeLabel, isNull);
      expect(initial.planLabel, 'Plan: Sin plan');

      final configured = initial.copyWith(
        plan: buildBettercapPlan(durationMinutes: 60),
      );
      expect(configured.timeLabel, '1:00:00');
      expect(configured.planLabel, 'Plan: Sin plan · 60 min');

      final running = configured.copyWith(
        planPhase: BettercapPlanPhase.running,
        elapsedSeconds: 65,
      );
      expect(running.timeLabel, '01:05/58:55');
      expect(running.planLabel, 'Plan: En ejecución · 60 min');

      final overnight = running.copyWith(elapsedSeconds: 7200);
      expect(overnight.timeLabel, '2:00:00/00:00');
    });

    test('isEngineReady requires a live engine in a ready phase', () {
      final engine = buildBettercapEngine();
      expect(
        const BettercapState.initial()
            .copyWith(engine: engine, enginePhase: BettercapEnginePhase.ready)
            .isEngineReady,
        isTrue,
      );
      expect(
        const BettercapState.initial()
            .copyWith(engine: engine, enginePhase: BettercapEnginePhase.running)
            .isEngineReady,
        isTrue,
      );
      expect(
        const BettercapState.initial()
            .copyWith(
              engine: engine,
              enginePhase: BettercapEnginePhase.degraded,
            )
            .isEngineReady,
        isTrue,
      );
      expect(
        const BettercapState.initial()
            .copyWith(engine: engine, enginePhase: BettercapEnginePhase.failed)
            .isEngineReady,
        isFalse,
      );
      expect(
        const BettercapState.initial()
            .copyWith(enginePhase: BettercapEnginePhase.ready)
            .isEngineReady,
        isFalse,
      );
    });
  });

  group('copyWith', () {
    test(
      'preserves values when omitted and clears sentinel fields with null',
      () {
        final engine = buildBettercapEngine();
        const error = GenericError();
        final plan = buildBettercapPlan();
        final execution = BettercapExecution(
          plan: plan,
          startedAt: DateTime(2026, 10, 30, 12),
        );
        final event = _event(7, tag: 'sys.log');
        final full = const BettercapState.initial().copyWith(
          engine: engine,
          error: error,
          hostsError: error,
          selectedInterface: 'eth0',
          plan: plan,
          execution: execution,
          selectedEvent: event,
          notice: 'aviso',
          restoreWarning: 'restauracion',
        );

        final same = full.copyWith();
        expect(same.engine, engine);
        expect(same.error, error);
        expect(same.hostsError, error);
        expect(same.selectedInterface, 'eth0');
        expect(same.plan, plan);
        expect(same.execution, execution);
        expect(same.selectedEvent, event);
        expect(same.notice, 'aviso');
        expect(same.restoreWarning, 'restauracion');

        final cleared = full.copyWith(
          engine: null,
          error: null,
          hostsError: null,
          selectedInterface: null,
          plan: null,
          execution: null,
          selectedEvent: null,
          notice: null,
          restoreWarning: null,
        );
        expect(cleared.engine, isNull);
        expect(cleared.error, isNull);
        expect(cleared.hostsError, isNull);
        expect(cleared.selectedInterface, isNull);
        expect(cleared.plan, isNull);
        expect(cleared.execution, isNull);
        expect(cleared.selectedEvent, isNull);
        expect(cleared.notice, isNull);
        expect(cleared.restoreWarning, isNull);
      },
    );
  });

  group('equality cost', () {
    test('large lists compare by revision and length, not by element', () {
      final left = const BettercapState.initial().copyWith(
        hosts: [_host('aa:bb:cc:dd:ee:01', ipv4: '192.168.1.20')],
        hostsRevision: 7,
        events: [_event(1)],
        eventsRevision: 3,
        tagCounts: const {'endpoint.new': 2, 'sys.log': 3},
        targetMacs: const {'aa:bb:cc:dd:ee:01'},
      );
      final right = const BettercapState.initial().copyWith(
        hosts: [_host('aa:bb:cc:dd:ee:99', ipv4: '10.0.0.9')],
        hostsRevision: 7,
        events: [_event(99, tag: 'sys.log')],
        eventsRevision: 3,
        tagCounts: const {'net.sniff.packet': 2, 'dns.spoof': 3},
        targetMacs: const {'aa:bb:cc:dd:ee:01'},
      );

      expect(left, right);
      expect(left.hashCode, right.hashCode);
      expect(left.targetCount, right.targetCount);
    });

    test('scalar changes, revisions and lengths break equality', () {
      final base = const BettercapState.initial().copyWith(events: [_event(1)]);

      expect(base.copyWith(view: BettercapView.hosts), isNot(base));
      expect(
        base.copyWith(enginePhase: BettercapEnginePhase.ready),
        isNot(base),
      );
      expect(base.copyWith(planPhase: BettercapPlanPhase.running), isNot(base));
      expect(base.copyWith(elapsedSeconds: 1), isNot(base));
      expect(base.copyWith(notice: 'aviso'), isNot(base));
      expect(base.copyWith(allTargets: false), isNot(base));
      expect(base.copyWith(eventsRevision: 1), isNot(base));
      expect(base.copyWith(receivedEvents: 1), isNot(base));
      expect(base.copyWith(events: [_event(1), _event(2)]), isNot(base));
      expect(base.copyWith(selectedEvent: _event(1)), isNot(base));
      expect(
        base.copyWith(draft: const BettercapPlanDraft(durationMinutes: 7)),
        isNot(base),
      );

      final invalid = base.copyWith(
        validationErrors: [const InvalidOperation('targets_empty')],
      );
      expect(invalid, isNot(base));
      expect(
        invalid.copyWith(
          validationErrors: [const InvalidOperation('targets_empty')],
        ),
        invalid,
      );
    });

    test('tagCounts comparison uses size and total, not the keys', () {
      const left = BettercapState.initial();
      final a = left.copyWith(tagCounts: const {'a': 2, 'b': 3});
      final b = left.copyWith(tagCounts: const {'c': 5});
      final c = left.copyWith(tagCounts: const {'c': 2, 'd': 3});

      expect(a, isNot(b));
      expect(a, c);
      expect(a.hashCode, c.hashCode);
    });

    test('timeline counters expose the configured constants', () {
      expect(BettercapConstants.eventsVisibleWindow, 120);
      expect(BettercapConstants.eventsCapacity, 500);
    });
  });
}
