import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/bettercap/components/bettercap_panel/cubit/bettercap_cubit.dart';
import 'package:dry_devil/modules/bettercap/components/bettercap_panel/cubit/bettercap_state.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_constants.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_discovery_report.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_engine_notice.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_engine_phase.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_event.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_event_filter.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_exception_texts.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_execution.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_host.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_interface.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_plan.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_plan_draft.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_run.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_stop_report.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_technique.dart';
import 'package:dry_devil/modules/bettercap/entities/nmap_assist_suggestion.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_engine/input_output/discover_hosts/discover_hosts_output.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_engine/input_output/list_interfaces/list_interfaces_output.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_engine/input_output/read_modules/read_modules_output.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_engine/input_output/refresh_hosts/refresh_hosts_output.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_engine/input_output/start_engine/start_engine_output.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_engine/input_output/stop_engine/stop_engine_output.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_history/input_output/list_runs/list_runs_output.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_plan/input_output/load_draft/load_draft_output.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_plan/input_output/save_draft/save_draft_output.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_plan/input_output/start_plan/start_plan_output.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_plan/input_output/stop_plan/stop_plan_output.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_plan/input_output/validate_plan/validate_plan_output.dart';
import 'package:dry_devil/modules/bettercap/services/bettercap_nmap_assist/input_output/run_nmap_assist/run_nmap_assist_output.dart';
import 'package:dry_devil/modules/settings/entities/app_settings.dart';
import 'package:dry_devil/modules/settings/entities/nmap_assist_level.dart';
import 'package:dry_devil/modules/settings/services/settings/input_output/load_settings/load_settings_output.dart';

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

const Duration _batchWindow = BettercapConstants.eventBatchInterval;
const Duration _draftDebounce = Duration(milliseconds: 500);
const Duration _tickInterval = Duration(seconds: 1);

/// Arnés con servicios falsos, streams controlables y timers manuales.
final class _Harness {
  final FakeBettercapEngineService engine = FakeBettercapEngineService();
  final FakeBettercapPlanService plan = FakeBettercapPlanService();
  final FakeBettercapHistoryService history = FakeBettercapHistoryService();
  final FakePortProbe probe = FakePortProbe();
  final FakeBettercapTimers timers = FakeBettercapTimers();
  final StreamController<BettercapEvent> events =
      StreamController<BettercapEvent>.broadcast();
  final StreamController<BettercapEngineNotice> notices =
      StreamController<BettercapEngineNotice>.broadcast();
  final List<BettercapState> emissions = [];

  final FakeBettercapSettingsService? settings;
  final FakeBettercapNmapAssistService? assist;
  final DateTime Function()? _clock;
  final Duration nmapAssistInterval;

  StreamSubscription<BettercapState>? _subscription;

  _Harness({
    this.settings,
    this.assist,
    DateTime Function()? now,
    this.nmapAssistInterval = BettercapConstants.nmapAssistInterval,
  }) : _clock = now;

  late final BettercapCubit cubit = BettercapCubit(
    engineService: engine,
    planService: plan,
    historyService: history,
    portProbe: probe,
    settingsService: settings,
    nmapAssistService: assist,
    now: _clock ?? () => DateTime(2026, 10, 30, 12),
    timerFactory: timers.call,
    batchWindow: _batchWindow,
    draftDebounce: _draftDebounce,
    tickInterval: _tickInterval,
    discoveryRetryDelay: Duration.zero,
    nmapAssistInterval: nmapAssistInterval,
  );

  void trackEmissions() {
    _subscription = cubit.stream.listen(emissions.add);
  }

  Future<void> dispose() async {
    final subscription = _subscription;
    if (subscription != null) await subscription.cancel();
    if (!cubit.isClosed) await cubit.close();
    await events.close();
    await notices.close();
  }
}

_Harness _harness({
  FakeBettercapSettingsService? settings,
  FakeBettercapNmapAssistService? assist,
  DateTime Function()? now,
  Duration nmapAssistInterval = BettercapConstants.nmapAssistInterval,
}) {
  final harness = _Harness(
    settings: settings,
    assist: assist,
    now: now,
    nmapAssistInterval: nmapAssistInterval,
  );
  addTearDown(harness.dispose);
  return harness;
}

BettercapHost _host(String mac, {String? ipv4}) =>
    BettercapHost(mac: mac, ipv4: ipv4);

List<BettercapHost> _hosts(int count) => [
  for (var index = 0; index < count; index++)
    _host(
      'aa:bb:cc:dd:ee:${index.toString().padLeft(2, '0')}',
      ipv4: '10.0.0.${index + 1}',
    ),
];

BettercapEvent _event(
  int seq, {
  String tag = 'endpoint.new',
  bool malformed = false,
  String rawJson = '{}',
}) => BettercapEvent(
  seq: seq,
  tag: tag,
  time: DateTime(2026, 10, 30, 12),
  rawJson: rawJson,
  malformed: malformed,
);

BettercapRun _run(String id) => BettercapRun(
  id: id,
  startedAt: DateTime(2026, 10, 30, 12),
  endedAt: DateTime(2026, 10, 30, 12, 5),
  interfaceName: 'eth0',
  targets: const [],
  techniques: const {},
  durationSeconds: 300,
  reason: BettercapStopReason.manual,
  result: BettercapRunResult.stopped,
);

/// Configura el motor falso con stream propio y lo deja listo.
Future<void> _startEngine(
  _Harness harness, {
  List<BettercapHost> hosts = const [],
}) async {
  harness.engine.listInterfacesOutput = const ListBettercapInterfacesSuccess([
    _eth0,
  ]);
  harness.engine.refreshOutput = RefreshBettercapHostsSuccess(hosts);
  harness.engine.startOutput = StartBettercapEngineSuccess(
    buildBettercapEngine(
      events: harness.events.stream,
      notices: harness.notices.stream,
    ),
  );
  await harness.cubit.initialize();
  await harness.cubit.startEngine();
}

/// Valida y arranca un plan sobre el motor ya listo.
Future<BettercapPlan> _startPlan(
  _Harness harness, {
  BettercapPlan? plan,
  BettercapExecution? execution,
}) async {
  final target = plan ?? buildBettercapPlan(durationMinutes: 5);
  harness.plan.validateOutput = ValidateBettercapPlanSuccess(target);
  harness.plan.startOutput = StartBettercapPlanSuccess(
    execution ??
        BettercapExecution(plan: target, startedAt: DateTime(2026, 10, 30, 12)),
  );
  await harness.cubit.startPlan();
  return target;
}

Future<void> _deliver(_Harness harness, Iterable<BettercapEvent> events) async {
  for (final event in events) {
    harness.events.add(event);
  }
  await pumpEventQueue(times: 20);
}

Future<void> _flush(_Harness harness) async {
  harness.timers.fireFor(_batchWindow);
  await pumpEventQueue(times: 10);
}

Future<void> _notice(_Harness harness, BettercapEngineNotice notice) async {
  harness.notices.add(notice);
  await pumpEventQueue(times: 10);
}

void main() {
  group('initialize', () {
    test('loads interfaces, draft, history and probes busy ports', () async {
      final harness = _harness();
      harness.engine.listInterfacesOutput =
          const ListBettercapInterfacesSuccess([_wlan0, _eth0]);
      harness.plan.loadOutput = const LoadBettercapDraftSuccess(
        BettercapPlanDraft(
          interfaceName: 'wlan0',
          techniques: {BettercapTechnique.httpProxy},
          exportEvents: true,
        ),
      );
      harness.history.listOutput = ListBettercapRunsSuccess([
        _run('a'),
        _run('b'),
      ]);
      harness.probe.busy = {8080};

      await harness.cubit.initialize();

      final state = harness.cubit.state;
      expect(state.initialized, isTrue);
      expect(state.busy, isFalse);
      expect(state.error, isNull);
      expect(state.interfaces, [_wlan0, _eth0]);
      expect(state.selectedInterface, 'wlan0');
      expect(state.draft.interfaceName, 'wlan0');
      expect(state.exportEnabled, isTrue);
      expect(state.history.length, 2);
      expect(harness.cubit.busyPorts, {8080});
      expect(harness.probe.lastPorts, [8080]);
      expect(harness.engine.listInterfacesCalls, 1);
      expect(harness.plan.loadCalls, 1);
      expect(harness.history.listCalls, 1);
      expect(harness.cubit.now(), DateTime(2026, 10, 30, 12));
    });

    test('falls back to the default interface and fixes the draft', () async {
      final harness = _harness();
      harness.engine.listInterfacesOutput =
          const ListBettercapInterfacesSuccess([_wlan0, _eth0]);
      harness.plan.loadOutput = const LoadBettercapDraftSuccess(
        BettercapPlanDraft(interfaceName: ''),
      );

      await harness.cubit.initialize();

      expect(harness.cubit.state.selectedInterface, 'eth0');
      expect(harness.cubit.state.draft.interfaceName, 'eth0');
    });

    test('uses the first interface when none is default', () async {
      final harness = _harness();
      harness.engine.listInterfacesOutput =
          const ListBettercapInterfacesSuccess([_wlan0]);

      await harness.cubit.initialize();

      expect(harness.cubit.state.selectedInterface, 'wlan0');
      expect(harness.cubit.state.draft.interfaceName, 'wlan0');
    });

    test('is idempotent across repeated calls', () async {
      final harness = _harness();
      harness.engine.listInterfacesOutput =
          const ListBettercapInterfacesSuccess([_eth0]);

      await harness.cubit.initialize();
      final first = harness.cubit.state;
      await harness.cubit.initialize();

      expect(harness.cubit.state, first);
      expect(harness.engine.listInterfacesCalls, 1);
      expect(harness.plan.loadCalls, 1);
      expect(harness.history.listCalls, 1);
    });

    test('surfaces interface and draft failures without aborting', () async {
      final harness = _harness();
      harness.engine.listInterfacesOutput = const ListBettercapInterfacesFailed(
        InvalidOperation('interfaces_unavailable'),
      );
      harness.plan.loadOutput = const LoadBettercapDraftSuccess(
        BettercapPlanDraft(),
      );

      await harness.cubit.initialize();

      expect(harness.cubit.state.initialized, isTrue);
      expect(harness.cubit.state.busy, isFalse);
      expect(harness.cubit.state.error?.code, 'interfaces_unavailable');
      expect(harness.cubit.state.notice, isNull);
    });

    test('keeps the first error when later loads also fail', () async {
      final harness = _harness();
      harness.engine.listInterfacesOutput = const ListBettercapInterfacesFailed(
        InvalidOperation('interfaces_unavailable'),
      );
      harness.plan.loadOutput = const LoadBettercapDraftFailed(
        InvalidOperation('targets_empty'),
      );
      harness.history.listOutput = const ListBettercapRunsFailed(
        InvalidOperation('history_save_failed'),
      );

      await harness.cubit.initialize();

      expect(harness.cubit.state.error?.code, 'interfaces_unavailable');
    });

    test('does nothing after the cubit is closed', () async {
      final harness = _harness();
      await harness.cubit.close();

      await harness.cubit.initialize();

      expect(harness.engine.listInterfacesCalls, 0);
    });
  });

  group('views', () {
    test('selectView ignores the current view and clears the notice', () async {
      final harness = _harness();
      harness.trackEmissions();

      harness.cubit.selectView(BettercapView.session);
      await pumpEventQueue();
      expect(harness.emissions, isEmpty);

      harness.cubit.selectView(BettercapView.hosts);
      await pumpEventQueue();
      expect(harness.cubit.state.view, BettercapView.hosts);
      expect(harness.emissions.length, 1);
    });

    test('nextView and previousView wrap around', () async {
      final harness = _harness();

      harness.cubit.previousView();
      expect(harness.cubit.state.view, BettercapView.plan);

      harness.cubit.nextView();
      expect(harness.cubit.state.view, BettercapView.session);

      harness.cubit.nextView();
      expect(harness.cubit.state.view, BettercapView.hosts);
    });
  });

  group('interfaces', () {
    test('selectInterface clears targets and persists the draft', () async {
      final harness = _harness();
      final hosts = [
        _host('aa:bb:cc:dd:ee:01', ipv4: '192.168.1.20'),
        _host('aa:bb:cc:dd:ee:02', ipv4: '192.168.1.21'),
      ];
      await _startEngine(harness, hosts: hosts);

      harness.cubit.toggleTarget('aa:bb:cc:dd:ee:01');
      expect(harness.cubit.state.targetCount, 1);
      expect(harness.cubit.state.allTargets, isFalse);

      harness.cubit.selectInterface('wlan0');

      expect(harness.cubit.state.selectedInterface, 'wlan0');
      expect(harness.cubit.state.draft.interfaceName, 'wlan0');
      expect(harness.cubit.state.targetCount, 0);
      expect(harness.cubit.state.allTargets, isTrue);
      expect(harness.plan.saveCalls, 0);

      harness.timers.fireFor(_draftDebounce);
      await pumpEventQueue();
      expect(harness.plan.saveCalls, 1);

      harness.cubit.selectInterface('wlan0');
      expect(harness.plan.saveCalls, 1);
    });

    test(
      'refreshInterfaces keeps the selection and reports failures',
      () async {
        final harness = _harness();
        harness.engine.listInterfacesOutput =
            const ListBettercapInterfacesSuccess([_eth0]);
        await harness.cubit.initialize();

        harness.engine.listInterfacesOutput =
            const ListBettercapInterfacesSuccess([_wlan0]);
        await harness.cubit.refreshInterfaces();

        expect(harness.cubit.state.selectedInterface, 'wlan0');
        expect(harness.cubit.state.draft.interfaceName, 'wlan0');
        expect(harness.cubit.state.error, isNull);

        harness.engine.listInterfacesOutput =
            const ListBettercapInterfacesFailed(
              InvalidOperation('interfaces_unavailable'),
            );
        await harness.cubit.refreshInterfaces();

        expect(harness.cubit.state.error?.code, 'interfaces_unavailable');
        expect(harness.cubit.state.notice, 'No hay interfaces de red con IPv4');
      },
    );
  });

  group('engine', () {
    test('startEngine subscribes, refreshes hosts and reads modules', () async {
      final harness = _harness();
      final hosts = _hosts(2);

      await _startEngine(harness, hosts: hosts);

      final state = harness.cubit.state;
      expect(state.engine, isNotNull);
      expect(state.enginePhase, BettercapEnginePhase.ready);
      expect(state.busy, isFalse);
      expect(state.hosts.length, 2);
      expect(state.hostsRevision, 1);
      expect(harness.engine.startCalls, 1);
      expect(harness.engine.lastStart?.interfaceName, 'eth0');
      expect(harness.engine.refreshCalls, 1);
      expect(harness.engine.lastRefresh?.force, isTrue);
      expect(harness.engine.modulesCalls, 1);

      await harness.cubit.startEngine();
      expect(harness.engine.startCalls, 1);
    });

    test('startEngine tolerates a failed module refresh', () async {
      final harness = _harness();
      harness.engine.modulesOutput = const ReadBettercapModulesFailed(
        InvalidOperation('modules_unavailable'),
      );

      await _startEngine(harness);

      expect(harness.cubit.state.engine, isNotNull);
      expect(harness.cubit.state.execution, isNull);
      expect(harness.cubit.state.error, isNull);
    });

    test(
      'startEngine refreshes modules when an execution is retained',
      () async {
        final harness = _harness();
        await _startEngine(harness);
        await _startPlan(harness);

        // Un cierre inesperado conserva la ejecución pero libera el motor.
        await _notice(harness, const BettercapProcessExited(0));
        expect(harness.cubit.state.execution, isNotNull);

        harness.engine.startOutput = StartBettercapEngineSuccess(
          buildBettercapEngine(
            events: harness.events.stream,
            notices: harness.notices.stream,
          ),
        );
        harness.engine.modulesOutput = const ReadBettercapModulesSuccess([
          BettercapModuleState(name: 'arp.spoof', running: true),
          BettercapModuleState(name: 'net.sniff', running: false),
        ]);

        await harness.cubit.startEngine();

        final execution = harness.cubit.state.execution;
        expect(execution, isNotNull);
        expect(execution!.runningModules, ['arp.spoof']);
        expect(execution.isRunning, isTrue);
      },
    );

    test('startEngine rejects a missing effective interface', () async {
      final harness = _harness();

      await harness.cubit.startEngine();

      expect(harness.engine.startCalls, 0);
      expect(harness.cubit.state.error?.code, 'invalid_interface');
      expect(
        harness.cubit.state.validationErrors.single.code,
        'invalid_interface',
      );
      expect(harness.cubit.state.enginePhase, BettercapEnginePhase.stopped);
    });

    final failurePhases = <String, BettercapEnginePhase>{
      'bettercap_unavailable': BettercapEnginePhase.missing,
      'engine_orphan': BettercapEnginePhase.orphan,
      'bettercap_orphan': BettercapEnginePhase.orphan,
      'bettercap_start': BettercapEnginePhase.failed,
    };

    for (final entry in failurePhases.entries) {
      test('startEngine maps ${entry.key} to ${entry.value.name}', () async {
        final harness = _harness();
        harness.engine.listInterfacesOutput =
            const ListBettercapInterfacesSuccess([_eth0]);
        await harness.cubit.initialize();
        harness.engine.startOutput = StartBettercapEngineFailed(
          InvalidOperation(entry.key),
        );

        await harness.cubit.startEngine();

        expect(harness.cubit.state.enginePhase, entry.value);
        expect(harness.cubit.state.error?.code, entry.key);
        expect(harness.cubit.state.busy, isFalse);
        expect(
          harness.cubit.state.notice,
          BettercapExceptionTexts.textFor(entry.key),
        );
      });
    }

    test('stopEngine clears the engine and reloads history', () async {
      final harness = _harness();
      await _startEngine(harness, hosts: _hosts(2));
      harness.cubit.toggleTarget('aa:bb:cc:dd:ee:00');
      expect(harness.cubit.state.allTargets, isFalse);
      harness.history.listOutput = ListBettercapRunsSuccess([_run('run-1')]);

      await harness.cubit.stopEngine();

      final state = harness.cubit.state;
      expect(state.engine, isNull);
      expect(state.enginePhase, BettercapEnginePhase.stopped);
      expect(state.plan, isNull);
      expect(state.execution, isNull);
      expect(state.busy, isFalse);
      expect(state.hostsLoading, isFalse);
      expect(state.targetMacs, isEmpty);
      expect(state.allTargets, isTrue);
      expect(state.restoreWarning, isNull);
      expect(state.notice, isNull);
      expect(state.history.single.id, 'run-1');
      expect(harness.engine.lastStop?.reason, BettercapStopReason.manual);
    });

    test('stopEngine warns when restoration failed', () async {
      final harness = _harness();
      await _startEngine(harness);
      harness.engine.stopOutput = const StopBettercapEngineSuccess(
        BettercapStopReport(restored: false),
      );

      await harness.cubit.stopEngine();

      final warning = BettercapExceptionTexts.textFor(
        'bettercap_restore_failed',
      );
      expect(harness.cubit.state.restoreWarning, warning);
      expect(harness.cubit.state.notice, warning);
    });

    test('stopEngine reports a failed stop', () async {
      final harness = _harness();
      await _startEngine(harness);
      harness.engine.stopOutput = const StopBettercapEngineFailed(
        InvalidOperation('bettercap_api_timeout'),
      );

      await harness.cubit.stopEngine();

      expect(harness.cubit.state.enginePhase, BettercapEnginePhase.failed);
      expect(harness.cubit.state.error?.code, 'bettercap_api_timeout');
      expect(harness.cubit.state.busy, isFalse);
    });

    test('stopEngine is a no-op without an engine', () async {
      final harness = _harness();
      await harness.cubit.initialize();

      await harness.cubit.stopEngine();

      expect(harness.engine.stopCalls, 0);
    });

    test('stopAll stops the engine and closes an active plan', () async {
      final harness = _harness();
      await _startEngine(harness);
      await _startPlan(harness);

      await harness.cubit.stopAll();

      expect(harness.engine.stopCalls, 1);
      expect(harness.cubit.state.engine, isNull);
      expect(harness.cubit.state.enginePhase, BettercapEnginePhase.stopped);
      expect(harness.cubit.state.planPhase, BettercapPlanPhase.finished);
      expect(harness.cubit.state.plan, isNull);
      expect(harness.cubit.state.execution, isNull);
    });

    test('engine notices drive the phase and the notice banner', () async {
      final harness = _harness();
      await _startEngine(harness);

      await _notice(harness, const BettercapEventsConnected());
      expect(harness.cubit.state.enginePhase, BettercapEnginePhase.ready);
      expect(harness.cubit.state.notice, 'Eventos conectados');

      await _notice(harness, const BettercapEventsDisconnected());
      expect(harness.cubit.state.enginePhase, BettercapEnginePhase.degraded);
      expect(
        harness.cubit.state.notice,
        BettercapExceptionTexts.textFor('bettercap_events_disconnected'),
      );

      await _notice(harness, const BettercapEventsGap());
      expect(harness.cubit.state.notice, 'Puede haber eventos faltantes');

      await _notice(harness, const BettercapDegraded());
      expect(harness.cubit.state.enginePhase, BettercapEnginePhase.degraded);
    });

    test('process exit clears the engine and reloads history', () async {
      final harness = _harness();
      await _startEngine(harness);
      harness.history.listOutput = ListBettercapRunsSuccess([_run('run-2')]);

      await _notice(harness, const BettercapProcessExited(0));

      expect(harness.cubit.state.engine, isNull);
      expect(harness.cubit.state.enginePhase, BettercapEnginePhase.stopped);
      expect(harness.cubit.state.notice, 'Motor detenido');
      expect(harness.cubit.state.history.single.id, 'run-2');
    });

    test('unexpected process exit marks the engine as failed', () async {
      final harness = _harness();
      await _startEngine(harness);

      await _notice(harness, const BettercapProcessExited(1));

      expect(harness.cubit.state.engine, isNull);
      expect(harness.cubit.state.enginePhase, BettercapEnginePhase.failed);
      expect(harness.cubit.state.error?.code, 'bettercap_engine_lost');
      expect(
        harness.cubit.state.notice,
        BettercapExceptionTexts.textFor('bettercap_engine_lost'),
      );
    });

    test('process exit while running closes or fails the plan', () async {
      final finished = _harness();
      await _startEngine(finished);
      await _startPlan(finished);
      await _notice(finished, const BettercapProcessExited(0));
      expect(finished.cubit.state.planPhase, BettercapPlanPhase.finished);

      final failed = _harness();
      await _startEngine(failed);
      await _startPlan(failed);
      await _notice(failed, const BettercapProcessExited(1));
      expect(failed.cubit.state.planPhase, BettercapPlanPhase.failed);
      expect(failed.cubit.state.enginePhase, BettercapEnginePhase.failed);
    });

    test('events connected restores running when a plan is active', () async {
      final harness = _harness();
      await _startEngine(harness);
      await _startPlan(harness);

      await _notice(harness, const BettercapEventsConnected());

      expect(harness.cubit.state.enginePhase, BettercapEnginePhase.running);
    });
  });

  group('hosts', () {
    test(
      'refreshHosts sorts, clamps the page and drops stale targets',
      () async {
        final harness = _harness();
        final target = _host('aa:bb:cc:dd:ee:02', ipv4: '10.0.0.200');
        final other = _host('aa:bb:cc:dd:ee:05', ipv4: '10.0.0.5');
        await _startEngine(harness, hosts: [target, other]);
        harness.cubit.deselectAllTargets();
        harness.cubit.toggleTarget(target.mac);
        expect(harness.cubit.state.targetCount, 1);
        expect(harness.cubit.state.allTargets, isFalse);

        harness.engine.refreshOutput = RefreshBettercapHostsSuccess([
          _host('aa:bb:cc:dd:ee:03', ipv4: '10.0.0.3'),
          _host('aa:bb:cc:dd:ee:01', ipv4: '10.0.0.1'),
          _host('aa:bb:cc:dd:ee:04'),
        ]);
        await harness.cubit.refreshHosts();

        final state = harness.cubit.state;
        expect(
          [for (final host in state.hosts) host.mac],
          ['aa:bb:cc:dd:ee:01', 'aa:bb:cc:dd:ee:03', 'aa:bb:cc:dd:ee:04'],
        );
        expect(state.hostsRevision, 2);
        expect(state.hostsLoading, isFalse);
        expect(state.targetCount, 0);
        expect(state.notice, 'Objetivo ya no visible: 10.0.0.200');
      },
    );

    test(
      'refreshHosts reports failures and ignores a missing engine',
      () async {
        final harness = _harness();
        await harness.cubit.refreshHosts();
        expect(harness.engine.refreshCalls, 0);

        await _startEngine(harness);
        harness.engine.refreshOutput = const RefreshBettercapHostsFailed(
          InvalidOperation('bettercap_api_timeout'),
        );
        await harness.cubit.refreshHosts();

        expect(harness.cubit.state.hostsLoading, isFalse);
        expect(harness.cubit.state.hostsError?.code, 'bettercap_api_timeout');
        expect(
          harness.cubit.state.notice,
          BettercapExceptionTexts.textFor('bettercap_api_timeout'),
        );
      },
    );

    test('toggleTarget enforces the selection limit', () async {
      final harness = _harness();
      await _startEngine(harness, hosts: _hosts(17));
      expect(harness.cubit.state.allTargets, isTrue);

      // Con «todos» activo, tocar un host lo excluye: quedan 16 explícitos.
      harness.cubit.toggleTarget('aa:bb:cc:dd:ee:00');
      expect(harness.cubit.state.allTargets, isFalse);
      expect(harness.cubit.state.targetCount, 16);
      expect(harness.cubit.state.error, isNull);

      // Volver a incluir el excluido supera el tope de 16.
      harness.cubit.toggleTarget('aa:bb:cc:dd:ee:00');

      expect(harness.cubit.state.targetCount, 16);
      expect(harness.cubit.state.error?.code, 'targets_max');
      expect(harness.cubit.state.validationErrors.single.code, 'targets_max');
      expect(harness.cubit.state.notice, 'Máximo 16 objetivos');

      // Desmarcar otro host vuelve a 15.
      harness.cubit.toggleTarget('aa:bb:cc:dd:ee:01');
      expect(harness.cubit.state.targetCount, 15);

      harness.cubit.selectAllTargets();
      expect(harness.cubit.state.allTargets, isTrue);
      expect(harness.cubit.state.targetCount, 0);
      expect(harness.cubit.state.effectiveTargetCount, 17);
    });

    test('toggleTarget ignores hosts without IPv4 or unknown MACs', () async {
      final harness = _harness();
      final withoutIpv4 = _host('aa:bb:cc:dd:ee:01');
      await _startEngine(harness, hosts: [withoutIpv4]);

      harness.cubit.toggleTarget(withoutIpv4.mac);
      harness.cubit.toggleTarget('ff:ff:ff:ff:ff:ff');

      expect(harness.cubit.state.targetCount, 0);
      expect(harness.cubit.state.allTargets, isTrue);
      expect(harness.cubit.state.error, isNull);

      harness.cubit.selectAllTargets();
      expect(harness.cubit.state.targetCount, 0);
      expect(harness.cubit.state.allTargets, isTrue);
    });

    test('host events update the list and prune lost targets', () async {
      final harness = _harness();
      await _startEngine(harness);

      await _deliver(harness, [
        _event(
          1,
          tag: 'endpoint.new',
          rawJson: '{"mac":"aa:bb:cc:dd:ee:01","ipv4":"192.168.1.20"}',
        ),
        _event(
          2,
          tag: 'endpoint.new',
          rawJson: '{"mac":"aa:bb:cc:dd:ee:02","ipv4":"192.168.1.21"}',
        ),
      ]);
      await _flush(harness);

      expect(harness.cubit.state.hosts, hasLength(2));
      expect(harness.cubit.state.allTargets, isTrue);

      // En modo «todos», perder un host no rompe la selección.
      await _deliver(harness, [
        _event(
          3,
          tag: 'endpoint.lost',
          rawJson: '{"mac":"aa:bb:cc:dd:ee:02","ipv4":"192.168.1.21"}',
        ),
      ]);
      await _flush(harness);

      expect(harness.cubit.state.hosts.single.mac, 'aa:bb:cc:dd:ee:01');
      expect(harness.cubit.state.targetCount, 0);
      expect(harness.cubit.state.allTargets, isTrue);
      expect(harness.cubit.state.effectiveTargetCount, 1);

      // Recuperamos el segundo host y pasamos a selección explícita.
      await _deliver(harness, [
        _event(
          4,
          tag: 'endpoint.new',
          rawJson: '{"mac":"aa:bb:cc:dd:ee:02","ipv4":"192.168.1.21"}',
        ),
      ]);
      await _flush(harness);

      harness.cubit.deselectAllTargets();
      harness.cubit.toggleTarget('aa:bb:cc:dd:ee:02');
      expect(harness.cubit.state.allTargets, isFalse);
      expect(harness.cubit.state.targetCount, 1);

      // La poda explícita sí avisa cuando cae un objetivo seleccionado.
      await _deliver(harness, [
        _event(
          5,
          tag: 'endpoint.lost',
          rawJson: '{"mac":"aa:bb:cc:dd:ee:02","ipv4":"192.168.1.21"}',
        ),
      ]);
      await _flush(harness);

      expect(harness.cubit.state.hosts.single.mac, 'aa:bb:cc:dd:ee:01');
      expect(harness.cubit.state.targetCount, 0);
      expect(harness.cubit.state.allTargets, isFalse);
      expect(
        harness.cubit.state.notice,
        'Objetivo ya no visible: 192.168.1.21',
      );
    });

    test('el estado inicial apunta a todos los objetivos', () {
      final harness = _harness();

      expect(harness.cubit.state.allTargets, isTrue);
      expect(harness.cubit.state.selectsAllTargets, isTrue);
      expect(harness.cubit.state.targetCount, 0);
    });

    test('toggleTarget desde todos excluye el host tocado', () async {
      final harness = _harness();
      await _startEngine(harness, hosts: _hosts(3));

      harness.cubit.toggleTarget('aa:bb:cc:dd:ee:00');

      final state = harness.cubit.state;
      expect(state.allTargets, isFalse);
      expect(state.targetCount, 2);
      expect(state.effectiveTargetCount, 2);
      expect(state.targetMacs, {'aa:bb:cc:dd:ee:01', 'aa:bb:cc:dd:ee:02'});
    });

    test('deselectAllTargets deja la selección vacía', () async {
      final harness = _harness();
      await _startEngine(harness, hosts: _hosts(3));

      harness.cubit.deselectAllTargets();

      final state = harness.cubit.state;
      expect(state.allTargets, isFalse);
      expect(state.targetMacs, isEmpty);
      expect(state.effectiveTargetCount, 0);

      harness.cubit.deselectAllTargets();
      expect(harness.cubit.state.allTargets, isFalse);
    });

    test(
      'selectAllTargets vuelve a todos y limpia la selección explícita',
      () async {
        final harness = _harness();
        await _startEngine(harness, hosts: _hosts(3));

        harness.cubit.toggleTarget('aa:bb:cc:dd:ee:00');
        expect(harness.cubit.state.allTargets, isFalse);

        harness.cubit.selectAllTargets();

        final state = harness.cubit.state;
        expect(state.allTargets, isTrue);
        expect(state.targetCount, 0);
        expect(state.effectiveTargetCount, 3);
      },
    );
  });

  group('discovery', () {
    test('startEngine arranca el descubrimiento automático', () async {
      final harness = _harness();

      await _startEngine(harness);

      expect(harness.engine.discoverCalls, 1);
      expect(harness.engine.lastDiscover, isNotNull);
      expect(harness.engine.pendingDiscoveries, 1);
      expect(harness.cubit.state.hostsLoading, isTrue);
    });

    test('un ciclo exitoso refresca y encadena otro', () async {
      final harness = _harness();
      await _startEngine(harness);
      harness.engine.refreshOutput = RefreshBettercapHostsSuccess(_hosts(2));

      harness.engine.completeDiscovery(
        const DiscoverBettercapHostsSuccess(BettercapDiscoveryReport(found: 2)),
      );
      await pumpEventQueue(times: 20);

      final state = harness.cubit.state;
      expect(state.hosts.length, 2);
      expect(state.hostsLoading, isFalse);
      expect(harness.engine.lastRefresh?.force, isTrue);
      expect(harness.engine.discoverCalls, 2);
      expect(harness.engine.pendingDiscoveries, 1);
      expect(state.notice ?? '', isNot(contains('Descubrimiento finalizado')));
    });

    test('un fallo de descubrimiento programa un reintento', () async {
      final harness = _harness();
      await _startEngine(harness);

      harness.engine.completeDiscovery(
        const DiscoverBettercapHostsFailed(
          InvalidOperation('bettercap_api_timeout'),
        ),
      );
      await pumpEventQueue(times: 20);

      final state = harness.cubit.state;
      expect(state.hostsError?.code, 'bettercap_api_timeout');
      expect(state.hostsLoading, isFalse);
      expect(harness.engine.discoverCalls, 2);
      expect(harness.engine.pendingDiscoveries, 1);
    });

    test('stopEngine cancela el descubrimiento en vuelo', () async {
      final harness = _harness();
      await _startEngine(harness);
      final discoverCalls = harness.engine.discoverCalls;

      await harness.cubit.stopEngine();
      await _flush(harness);

      expect(harness.engine.cancelCalls, 1);
      expect(harness.engine.discoverCalls, discoverCalls);
      expect(harness.cubit.state.hostsLoading, isFalse);
      expect(harness.cubit.state.enginePhase, BettercapEnginePhase.stopped);
    });

    for (final code in [0, 1]) {
      test('la salida del proceso ($code) detiene el descubrimiento', () async {
        final harness = _harness();
        await _startEngine(harness);
        final discoverCalls = harness.engine.discoverCalls;

        await _notice(harness, BettercapProcessExited(code));
        await _flush(harness);

        expect(harness.engine.cancelCalls, 1);
        expect(harness.engine.discoverCalls, discoverCalls);
        expect(harness.cubit.state.hostsLoading, isFalse);
        expect(
          harness.cubit.state.enginePhase,
          code == 0
              ? BettercapEnginePhase.stopped
              : BettercapEnginePhase.failed,
        );
      });
    }

    test('close cancela el descubrimiento en vuelo sin emitir', () async {
      final harness = _harness();
      await _startEngine(harness);
      harness.trackEmissions();
      await pumpEventQueue(times: 10);
      final before = harness.emissions.length;

      await harness.cubit.close();
      await pumpEventQueue(times: 20);

      expect(harness.engine.cancelCalls, 1);
      expect(harness.engine.discoverCalls, 1);
      expect(harness.emissions.length, before);
    });

    test('startEngine fallido no arranca el descubrimiento', () async {
      final harness = _harness();
      harness.engine.listInterfacesOutput =
          const ListBettercapInterfacesSuccess([_eth0]);
      await harness.cubit.initialize();
      harness.engine.startOutput = const StartBettercapEngineFailed(
        GenericError(),
      );

      await harness.cubit.startEngine();

      expect(harness.engine.discoverCalls, 0);
      expect(harness.engine.pendingDiscoveries, 0);
      expect(harness.cubit.state.enginePhase, BettercapEnginePhase.failed);
    });

    test('un segundo startEngine no duplica el bucle', () async {
      final harness = _harness();
      await _startEngine(harness);

      await harness.cubit.startEngine();
      await pumpEventQueue(times: 10);

      expect(harness.engine.discoverCalls, 1);
      expect(harness.engine.pendingDiscoveries, 1);
    });

    test('con hosts ya poblados no marca hostsLoading', () async {
      final harness = _harness();
      await _startEngine(harness, hosts: _hosts(1));
      expect(harness.cubit.state.hosts.length, 1);
      expect(harness.cubit.state.hostsLoading, isFalse);

      harness.trackEmissions();
      harness.engine.refreshOutput = RefreshBettercapHostsSuccess(_hosts(2));
      harness.engine.completeDiscovery(
        const DiscoverBettercapHostsSuccess(BettercapDiscoveryReport(found: 2)),
      );
      await pumpEventQueue(times: 20);

      expect(harness.cubit.state.hosts.length, 2);
      expect(harness.cubit.state.hostsLoading, isFalse);
      expect(harness.emissions.every((state) => !state.hostsLoading), isTrue);
      expect(harness.engine.discoverCalls, 2);
    });
  });

  group('events', () {
    test('batches events and emits them on the timer', () async {
      final harness = _harness();
      await _startEngine(harness);

      await _deliver(harness, [_event(1), _event(2)]);

      expect(harness.cubit.state.events, isEmpty);
      expect(harness.timers.lastFor(_batchWindow), isNotNull);

      await _flush(harness);

      final state = harness.cubit.state;
      expect([for (final event in state.events) event.seq], [1, 2]);
      expect(state.receivedEvents, 2);
      expect(state.eventsRevision, 1);
      expect(state.droppedEvents, 0);
      expect(state.malformedEvents, 0);
      expect(state.pendingEvents, 0);
    });

    test('keeps a FIFO of 500 events and counts malformed ones', () async {
      final harness = _harness();
      await _startEngine(harness);

      await _deliver(harness, [
        for (var seq = 1; seq <= BettercapConstants.eventsCapacity + 1; seq++)
          _event(seq, malformed: seq == 1),
      ]);
      await _flush(harness);

      final state = harness.cubit.state;
      expect(state.events.length, BettercapConstants.eventsCapacity);
      expect(state.events.first.seq, 2);
      expect(state.events.last.seq, 501);
      expect(state.droppedEvents, 1);
      expect(state.malformedEvents, 1);
      expect(state.receivedEvents, 501);
    });

    test('bounds tag counts and groups the rest under otros', () async {
      final harness = _harness();
      await _startEngine(harness);

      await _deliver(harness, [
        for (var index = 0; index < BettercapConstants.maxTags + 2; index++)
          _event(index + 1, tag: 'tag.$index'),
      ]);
      await _flush(harness);

      final counts = harness.cubit.state.tagCounts;
      expect(counts[BettercapConstants.othersTag], 2);
      expect(counts['tag.0'], 1);
      expect(counts['tag.${BettercapConstants.maxTags - 1}'], 1);
      expect(counts.containsKey('tag.${BettercapConstants.maxTags}'), isFalse);

      await _deliver(harness, [_event(999, tag: '   ')]);
      await _flush(harness);

      expect(harness.cubit.state.tagCounts[BettercapConstants.othersTag], 3);
    });

    test('pause buffers pending events and resume publishes them', () async {
      final harness = _harness();
      await _startEngine(harness);
      await _deliver(harness, [_event(1)]);
      await _flush(harness);

      harness.cubit.pauseEvents();
      expect(harness.cubit.state.paused, isTrue);

      await _deliver(harness, [_event(2), _event(3)]);

      expect(harness.cubit.state.pendingEvents, 2);
      expect(harness.cubit.state.events.length, 1);

      harness.cubit.resumeEvents();

      final state = harness.cubit.state;
      expect(state.paused, isFalse);
      expect(state.pendingEvents, 0);
      expect([for (final event in state.events) event.seq], [1, 2, 3]);
      expect(state.receivedEvents, 3);
    });

    test('followLatest and showPreviousEvents move the 120 window', () async {
      final harness = _harness();
      await _startEngine(harness);
      await _deliver(harness, [
        for (var seq = 1; seq <= 250; seq++) _event(seq, tag: 'net.sniff.x'),
      ]);
      await _flush(harness);

      expect(harness.cubit.state.visibleEvents.length, 120);
      expect(harness.cubit.state.olderEventsCount, 130);

      harness.cubit.showPreviousEvents();
      expect(harness.cubit.state.visibleFrom, 120);
      expect(harness.cubit.state.follow, isFalse);
      expect(harness.cubit.state.visibleEvents.length, 120);
      expect(harness.cubit.state.visibleEvents.first.seq, 11);
      expect(harness.cubit.state.olderEventsCount, 10);

      harness.cubit.showPreviousEvents();
      expect(harness.cubit.state.visibleFrom, 130);
      expect(harness.cubit.state.olderEventsCount, 0);

      harness.cubit.showPreviousEvents();
      expect(harness.cubit.state.visibleFrom, 130);

      harness.cubit.followLatest();
      expect(harness.cubit.state.visibleFrom, 0);
      expect(harness.cubit.state.follow, isTrue);
      expect(harness.cubit.state.olderEventsCount, 130);
    });

    test('filtered flushes clamp visibleFrom to matching events', () async {
      final harness = _harness();
      await _startEngine(harness);
      harness.cubit.setEventFilter(BettercapEventFilter.hosts);

      await _deliver(harness, [
        for (var seq = 1; seq <= 130; seq++) _event(seq, tag: 'endpoint.new'),
        for (var seq = 131; seq <= 260; seq++) _event(seq, tag: 'sys.log'),
      ]);
      await _flush(harness);

      harness.cubit.showPreviousEvents();
      expect(harness.cubit.state.visibleFrom, 10);
      expect(harness.cubit.state.visibleEvents.length, 120);

      // Solo entran eventos que no cumplen el filtro: la ventana no se mueve.
      await _deliver(harness, [
        for (var seq = 261; seq <= 390; seq++) _event(seq, tag: 'sys.log'),
      ]);
      await _flush(harness);

      expect(harness.cubit.state.visibleFrom, 10);
      expect(harness.cubit.state.visibleEvents.length, 120);
      expect(
        harness.cubit.state.visibleEvents.every(
          (event) => event.tag == 'endpoint.new',
        ),
        isTrue,
      );
    });

    test('clearEvents resets counters and cancels the pending batch', () async {
      final harness = _harness();
      await _startEngine(harness);
      await _deliver(harness, [_event(1)]);
      await _flush(harness);
      harness.cubit.selectEvent(_event(1));
      final revision = harness.cubit.state.eventsRevision;

      harness.cubit.clearEvents();

      var state = harness.cubit.state;
      expect(state.events, isEmpty);
      expect(state.receivedEvents, 0);
      expect(state.tagCounts, isEmpty);
      expect(state.visibleFrom, 0);
      expect(state.droppedEvents, 0);
      expect(state.malformedEvents, 0);
      expect(state.pendingEvents, 0);
      expect(state.selectedEvent, isNull);
      expect(state.follow, isTrue);
      expect(state.eventsRevision, revision + 1);

      await _deliver(harness, [_event(2)]);
      harness.cubit.clearEvents();
      await _flush(harness);

      state = harness.cubit.state;
      expect(state.events, isEmpty);
      expect(state.eventsRevision, revision + 2);
    });

    test('selectEvent deduplicates by seq', () async {
      final harness = _harness();
      harness.trackEmissions();
      final first = _event(1);
      final second = _event(2);

      harness.cubit.selectEvent(first);
      await pumpEventQueue();
      expect(harness.cubit.state.selectedEvent, first);
      expect(harness.emissions.length, 1);

      harness.cubit.selectEvent(first);
      await pumpEventQueue();
      expect(harness.emissions.length, 1);

      harness.cubit.selectEvent(second.copyWith(seq: 1, tag: 'sys.log'));
      await pumpEventQueue();
      expect(harness.emissions.length, 1);

      harness.cubit.selectEvent(second);
      await pumpEventQueue();
      expect(harness.emissions.length, 2);

      harness.cubit.selectEvent(null);
      await pumpEventQueue();
      expect(harness.cubit.state.selectedEvent, isNull);
      expect(harness.emissions.length, 3);
    });

    test('setEventFilter resets follow and ignores repeats', () async {
      final harness = _harness();
      harness.trackEmissions();

      harness.cubit.setEventFilter(BettercapEventFilter.traffic);
      expect(harness.cubit.state.filter, BettercapEventFilter.traffic);
      expect(harness.cubit.state.visibleFrom, 0);
      expect(harness.cubit.state.follow, isTrue);

      harness.cubit.setEventFilter(BettercapEventFilter.traffic);
      await pumpEventQueue();
      expect(harness.emissions.length, 1);
    });
  });

  group('plan draft', () {
    test('updateDraft debounces persistence and cancels older saves', () async {
      final harness = _harness();
      await harness.cubit.initialize();

      harness.cubit.updateDraft(const BettercapPlanDraft(durationMinutes: 7));
      expect(harness.cubit.state.draft.durationMinutes, 7);
      expect(harness.cubit.state.planPhase, BettercapPlanPhase.configuring);
      expect(harness.plan.saveCalls, 0);

      harness.cubit.updateDraft(
        const BettercapPlanDraft(durationMinutes: 8, exportEvents: true),
      );
      expect(harness.cubit.state.exportEnabled, isTrue);

      harness.timers.fireFor(_draftDebounce);
      await pumpEventQueue();

      expect(harness.plan.saveCalls, 1);
      expect(harness.plan.lastSave?.draft.durationMinutes, 8);
      expect(harness.plan.lastSave?.draft.exportEvents, isTrue);
    });

    test('updateDraft reports a failed persistence', () async {
      final harness = _harness();
      await harness.cubit.initialize();
      harness.plan.saveOutput = const SaveBettercapDraftFailed(
        InvalidOperation('draft_save_failed'),
      );

      harness.cubit.updateDraft(const BettercapPlanDraft(durationMinutes: 9));
      harness.timers.fireFor(_draftDebounce);
      await pumpEventQueue();

      expect(harness.cubit.state.error?.code, 'draft_save_failed');
      expect(
        harness.cubit.state.notice,
        BettercapExceptionTexts.textFor('draft_save_failed'),
      );
    });

    test('toggleTechnique, consent and export update the draft', () async {
      final harness = _harness();
      await harness.cubit.initialize();

      harness.cubit.toggleTechnique(BettercapTechnique.arpSpoof);
      expect(
        harness.cubit.state.draft.techniques,
        contains(BettercapTechnique.arpSpoof),
      );

      harness.cubit.toggleTechnique(BettercapTechnique.arpSpoof);
      expect(
        harness.cubit.state.draft.techniques,
        isNot(contains(BettercapTechnique.arpSpoof)),
      );
      expect(harness.plan.saveCalls, 0);

      harness.cubit.setExportEnabled(true);
      expect(harness.cubit.state.exportEnabled, isTrue);
      expect(harness.cubit.state.draft.exportEvents, isTrue);

      harness.timers.fireFor(_draftDebounce);
      await pumpEventQueue();
      expect(harness.plan.saveCalls, 1);
    });
  });

  group('plan validation', () {
    test('validatePlan freezes the plan and probes proxy ports', () async {
      final harness = _harness();
      final plan = buildBettercapPlan();
      harness.probe.busy = {8080};
      harness.plan.validateOutput = ValidateBettercapPlanSuccess(plan);
      harness.cubit.updateDraft(
        const BettercapPlanDraft(
          techniques: {
            BettercapTechnique.httpProxy,
            BettercapTechnique.httpsProxy,
          },
        ),
      );

      await harness.cubit.validatePlan();

      expect(harness.plan.validateCalls, 1);
      expect(harness.plan.lastValidate?.busyPorts, {8080});
      expect(harness.probe.lastPorts?.toSet(), {8080, 8083});
      expect(harness.cubit.busyPorts, {8080});
      expect(harness.cubit.state.plan, plan);
      expect(harness.cubit.state.validationErrors, isEmpty);
      expect(harness.cubit.state.planPhase, BettercapPlanPhase.configuring);
      expect(harness.cubit.state.error, isNull);
    });

    test('validatePlan en modo todos envía solo los hosts con IPv4', () async {
      final harness = _harness();
      await _startEngine(
        harness,
        hosts: [
          _host('aa:bb:cc:dd:ee:01', ipv4: '192.168.1.20'),
          _host('aa:bb:cc:dd:ee:02', ipv4: '192.168.1.21'),
          _host('aa:bb:cc:dd:ee:03'),
        ],
      );
      expect(harness.cubit.state.allTargets, isTrue);

      await harness.cubit.validatePlan();

      final input = harness.plan.lastValidate!;
      expect(input.implicitTargets, isTrue);
      expect(
        [for (final host in input.hosts) host.mac],
        ['aa:bb:cc:dd:ee:01', 'aa:bb:cc:dd:ee:02'],
      );
      expect(input.hosts.length, harness.cubit.state.effectiveTargetCount);
      expect(harness.cubit.state.effectiveTargetCount, 2);
    });

    test(
      'validatePlan con selección explícita envía solo el MAC elegido',
      () async {
        final harness = _harness();
        await _startEngine(harness, hosts: _hosts(2));
        harness.cubit.deselectAllTargets();
        harness.cubit.toggleTarget('aa:bb:cc:dd:ee:01');
        expect(harness.cubit.state.allTargets, isFalse);

        await harness.cubit.validatePlan();

        final input = harness.plan.lastValidate!;
        expect(input.implicitTargets, isFalse);
        expect(
          [for (final host in input.hosts) host.mac],
          ['aa:bb:cc:dd:ee:01'],
        );
      },
    );

    test('validatePlan exposes every error returned by the service', () async {
      final harness = _harness();
      final errors = [
        const InvalidOperation('targets_empty'),
        const InvalidOperation('techniques_empty'),
      ];
      harness.plan.validateOutput = ValidateBettercapPlanFailed(
        errors.first,
        errors: errors,
      );

      await harness.cubit.validatePlan();

      expect(harness.cubit.state.plan, isNull);
      expect(
        [for (final error in harness.cubit.state.validationErrors) error.code],
        ['targets_empty', 'techniques_empty'],
      );
      expect(harness.cubit.state.notice, 'Selecciona al menos un objetivo');
      expect(harness.cubit.state.error, isNull);
    });

    test('validatePlan falls back to the single error', () async {
      final harness = _harness();
      harness.plan.validateOutput = const ValidateBettercapPlanFailed(
        InvalidOperation('duration_invalid'),
      );

      await harness.cubit.validatePlan();

      expect(
        harness.cubit.state.validationErrors.single.code,
        'duration_invalid',
      );
      expect(
        harness.cubit.state.notice,
        BettercapExceptionTexts.textFor('duration_invalid'),
      );
    });
  });

  group('plan execution', () {
    test('startPlan requires a ready engine', () async {
      final noEngine = _harness();
      await noEngine.cubit.startPlan();
      expect(noEngine.cubit.state.error?.code, 'engine_not_ready');
      expect(noEngine.plan.validateCalls, 0);
    });

    test('startPlan aborts when validation fails', () async {
      final harness = _harness();
      await _startEngine(harness);
      harness.plan.validateOutput = const ValidateBettercapPlanFailed(
        InvalidOperation('targets_empty'),
      );

      await harness.cubit.startPlan();

      expect(harness.cubit.state.busy, isFalse);
      expect(harness.plan.startCalls, 0);
      expect(harness.cubit.state.plan, isNull);
      expect(harness.cubit.state.validationErrors.single.code, 'targets_empty');
    });

    test('startPlan runs the plan and starts the elapsed timer', () async {
      final harness = _harness();
      await _startEngine(harness);

      final plan = await _startPlan(harness);

      var state = harness.cubit.state;
      expect(harness.plan.startCalls, 1);
      expect(harness.plan.lastStart?.plan, plan);
      expect(state.plan, plan);
      expect(state.execution, isNotNull);
      expect(state.planPhase, BettercapPlanPhase.running);
      expect(state.enginePhase, BettercapEnginePhase.running);
      expect(state.busy, isFalse);
      expect(state.elapsedSeconds, 0);
      expect(harness.timers.lastFor(_tickInterval), isNotNull);

      await harness.cubit.tick();
      expect(harness.cubit.state.elapsedSeconds, 1);

      harness.timers.fireFor(_tickInterval);
      await pumpEventQueue();
      expect(harness.cubit.state.elapsedSeconds, 2);

      final draft = harness.cubit.state.draft;
      harness.cubit.updateDraft(const BettercapPlanDraft(durationMinutes: 9));
      expect(harness.cubit.state.draft, draft);

      state = harness.cubit.state;
      expect(state.planPhase, BettercapPlanPhase.running);
    });

    test('tick only advances during a running plan', () async {
      final harness = _harness();
      await _startEngine(harness);

      await harness.cubit.tick();
      expect(harness.cubit.state.elapsedSeconds, 0);

      await _startPlan(harness);
      await harness.cubit.tick();
      expect(harness.cubit.state.elapsedSeconds, 1);

      await harness.cubit.stopPlan();
      await harness.cubit.tick();
      expect(harness.cubit.state.elapsedSeconds, 1);
    });

    test('startPlan reports a failed execution', () async {
      final harness = _harness();
      await _startEngine(harness);
      final plan = buildBettercapPlan();
      harness.plan.validateOutput = ValidateBettercapPlanSuccess(plan);
      harness.plan.startOutput = const StartBettercapPlanFailed(
        InvalidOperation('bettercap_module_start_failed'),
      );

      await harness.cubit.startPlan();

      expect(harness.cubit.state.planPhase, BettercapPlanPhase.failed);
      expect(harness.cubit.state.enginePhase, BettercapEnginePhase.ready);
      expect(harness.cubit.state.busy, isFalse);
      expect(harness.cubit.state.error?.code, 'bettercap_module_start_failed');
    });

    test(
      'stopPlan finishes, restores the engine and reloads history',
      () async {
        final harness = _harness();
        await _startEngine(harness);
        final plan = await _startPlan(harness);
        harness.history.listOutput = ListBettercapRunsSuccess([_run('run-3')]);

        await harness.cubit.stopPlan();

        final state = harness.cubit.state;
        expect(harness.plan.stopCalls, 1);
        expect(harness.plan.lastStop?.plan, plan);
        expect(state.planPhase, BettercapPlanPhase.finished);
        expect(state.enginePhase, BettercapEnginePhase.ready);
        expect(state.busy, isFalse);
        expect(state.restoreWarning, isNull);
        expect(state.notice, isNull);
        expect(state.history.single.id, 'run-3');
        expect(harness.timers.lastFor(_tickInterval)?.isActive, isFalse);
      },
    );

    test('stopPlan warns when ARP restoration failed', () async {
      final harness = _harness();
      await _startEngine(harness);
      await _startPlan(harness);
      harness.plan.stopOutput = const StopBettercapPlanSuccess(
        BettercapStopReport(restored: false),
      );

      await harness.cubit.stopPlan();

      final warning = BettercapExceptionTexts.textFor(
        'bettercap_restore_failed',
      );
      expect(harness.cubit.state.restoreWarning, warning);
      expect(harness.cubit.state.notice, warning);
    });

    test(
      'stopPlan reports a failed stop and is a no-op without a plan',
      () async {
        final empty = _harness();
        await empty.cubit.stopPlan();
        expect(empty.plan.stopCalls, 0);

        final harness = _harness();
        await _startEngine(harness);
        await _startPlan(harness);
        harness.plan.stopOutput = const StopBettercapPlanFailed(
          InvalidOperation('bettercap_api_timeout'),
        );

        await harness.cubit.stopPlan();

        expect(harness.cubit.state.planPhase, BettercapPlanPhase.failed);
        expect(harness.cubit.state.busy, isFalse);
        expect(harness.cubit.state.error?.code, 'bettercap_api_timeout');
      },
    );

    test('stopPlan keeps the phase when the engine is already gone', () async {
      final harness = _harness();
      await _startEngine(harness);
      await _startPlan(harness);
      await _notice(harness, const BettercapProcessExited(0));
      expect(harness.cubit.state.engine, isNull);

      await harness.cubit.stopPlan();

      expect(harness.cubit.state.planPhase, BettercapPlanPhase.finished);
      expect(harness.cubit.state.enginePhase, BettercapEnginePhase.stopped);
    });

    test('auto stop without an engine keeps the stopped phase', () async {
      final harness = _harness();
      await _startEngine(harness);
      await _startPlan(harness);
      await _notice(harness, const BettercapProcessExited(0));
      expect(harness.cubit.state.engine, isNull);

      await _notice(
        harness,
        const BettercapPlanAutoStopped(BettercapStopReason.timeout),
      );

      expect(harness.cubit.state.enginePhase, BettercapEnginePhase.stopped);
      expect(harness.cubit.state.planPhase, BettercapPlanPhase.finished);
    });

    test('auto stop with a lost engine and no engine keeps failed', () async {
      final harness = _harness();
      await _startEngine(harness);
      await _startPlan(harness);
      await _notice(harness, const BettercapProcessExited(1));
      expect(harness.cubit.state.engine, isNull);
      expect(harness.cubit.state.enginePhase, BettercapEnginePhase.failed);

      await _notice(
        harness,
        const BettercapPlanAutoStopped(BettercapStopReason.engineLost),
      );

      expect(harness.cubit.state.enginePhase, BettercapEnginePhase.failed);
      expect(harness.cubit.state.planPhase, BettercapPlanPhase.failed);
    });

    test('auto stop con motor nulo conserva la fase detenida', () async {
      final harness = _harness();
      await _startEngine(harness);
      await _startPlan(harness);

      // ignore: invalid_use_of_protected_member
      harness.cubit.emit(
        harness.cubit.state.copyWith(
          engine: null,
          enginePhase: BettercapEnginePhase.stopped,
        ),
      );
      await _notice(
        harness,
        const BettercapPlanAutoStopped(BettercapStopReason.manual),
      );

      expect(harness.cubit.state.enginePhase, BettercapEnginePhase.stopped);
      expect(harness.cubit.state.planPhase, BettercapPlanPhase.finished);
    });

    test('auto stop without engine reuses the failed phase', () async {
      final harness = _harness();
      await _startEngine(harness);
      await _startPlan(harness);
      await _notice(harness, const BettercapProcessExited(1));
      expect(harness.cubit.state.engine, isNull);

      await _notice(
        harness,
        const BettercapPlanAutoStopped(BettercapStopReason.failed),
      );

      expect(harness.cubit.state.enginePhase, BettercapEnginePhase.failed);
      expect(harness.cubit.state.planPhase, BettercapPlanPhase.failed);
    });

    final autoStops = <BettercapStopReason, String>{
      BettercapStopReason.timeout: 'Plan detenido automáticamente (7 min)',
      BettercapStopReason.engineLost: BettercapExceptionTexts.textFor(
        'bettercap_engine_lost',
      ),
      BettercapStopReason.failed: 'Plan detenido (Fallo)',
      BettercapStopReason.appExit: 'Plan detenido (Cierre de la app)',
      BettercapStopReason.manual: 'Plan detenido (Manual)',
    };

    for (final entry in autoStops.entries) {
      test('auto stop reflects ${entry.key.name}', () async {
        final harness = _harness();
        await _startEngine(harness);
        await _startPlan(harness, plan: buildBettercapPlan(durationMinutes: 7));

        await _notice(harness, BettercapPlanAutoStopped(entry.key));

        final state = harness.cubit.state;
        expect(
          state.planPhase,
          entry.key == BettercapStopReason.engineLost
              ? BettercapPlanPhase.failed
              : BettercapPlanPhase.finished,
        );
        expect(state.notice, entry.value);
        expect(state.busy, isFalse);
        expect(harness.timers.lastFor(_tickInterval)?.isActive, isFalse);
        expect(
          state.enginePhase,
          entry.key == BettercapStopReason.engineLost
              ? BettercapEnginePhase.failed
              : BettercapEnginePhase.ready,
        );

        if (entry.key == BettercapStopReason.timeout ||
            entry.key == BettercapStopReason.manual) {
          expect(state.restoreWarning, isNull);
        } else {
          expect(
            state.restoreWarning,
            BettercapExceptionTexts.textFor('bettercap_restore_failed'),
          );
        }
      });
    }
  });

  group('history and misc', () {
    test('loadHistory publishes runs and reports failures', () async {
      final harness = _harness();
      harness.history.listOutput = ListBettercapRunsSuccess([_run('run-4')]);

      await harness.cubit.loadHistory();
      expect(harness.cubit.state.history.single.id, 'run-4');

      harness.history.listOutput = const ListBettercapRunsFailed(
        InvalidOperation('history_save_failed'),
      );
      await harness.cubit.loadHistory();

      expect(harness.cubit.state.error?.code, 'history_save_failed');
      expect(
        harness.cubit.state.notice,
        BettercapExceptionTexts.textFor('history_save_failed'),
      );
    });

    test('setRestoreWarning and clearNotice update the banner', () async {
      final harness = _harness();
      await _startEngine(harness);

      harness.cubit.setRestoreWarning('restauracion pendiente');
      expect(harness.cubit.state.restoreWarning, 'restauracion pendiente');

      harness.cubit.clearNotice();
      await _notice(harness, const BettercapEventsGap());
      expect(harness.cubit.state.notice, isNotNull);

      harness.cubit.clearNotice();
      expect(harness.cubit.state.notice, isNull);

      harness.cubit.clearNotice();
      expect(harness.cubit.state.notice, isNull);
    });
  });

  group('nmap assist', () {
    const suggestion = NmapAssistSuggestion(
      mac: 'aa:bb:cc:dd:ee:09',
      ipv4: '192.168.1.50',
      hostname: 'camara',
      vendor: 'Axis',
    );

    test('initialize loads level 2 and the first refresh uses it', () async {
      final settings = FakeBettercapSettingsService(
        settings: const AppSettings(
          bettercapNmapAssistLevel: NmapAssistLevel.deepNames,
        ),
      );
      final assist = FakeBettercapNmapAssistService();
      final harness = _harness(settings: settings, assist: assist);
      const hosts = [
        BettercapHost(mac: 'aa:bb:cc:dd:ee:01', ipv4: '192.168.1.20'),
        BettercapHost(
          mac: 'aa:bb:cc:dd:ee:02',
          ipv4: '192.168.1.21',
          hostname: 'router',
        ),
      ];

      await _startEngine(harness, hosts: hosts);
      await pumpEventQueue();

      expect(settings.loadCalls, 1);
      expect(assist.runCalls, 1);
      expect(assist.lastInput?.level, NmapAssistLevel.deepNames.value);
      expect(assist.lastInput?.subnet, '192.168.1.10/24');
      expect(assist.lastInput?.unnamedIps, ['192.168.1.20']);
    });

    test('level off disables the assist', () async {
      final settings = FakeBettercapSettingsService(
        settings: const AppSettings(
          bettercapNmapAssistLevel: NmapAssistLevel.off,
        ),
      );
      final assist = FakeBettercapNmapAssistService();
      final harness = _harness(settings: settings, assist: assist);

      await _startEngine(harness);
      await pumpEventQueue();

      expect(assist.runCalls, 0);
    });

    test('a failed settings load falls back to level 1', () async {
      final settings = FakeBettercapSettingsService()
        ..loadOutput = const LoadSettingsFailed(
          InvalidOperation('settings_unavailable'),
        );
      final assist = FakeBettercapNmapAssistService();
      final harness = _harness(settings: settings, assist: assist);

      await _startEngine(harness);
      await pumpEventQueue();

      expect(settings.loadCalls, 1);
      expect(assist.lastInput?.level, NmapAssistLevel.defaultLevel.value);
    });

    test('without a settings service the level defaults to 1', () async {
      final assist = FakeBettercapNmapAssistService();
      final harness = _harness(assist: assist);

      await _startEngine(harness);
      await pumpEventQueue();

      expect(assist.lastInput?.level, NmapAssistLevel.defaultLevel.value);
    });

    test('without an assist service the refresh stays native', () async {
      final settings = FakeBettercapSettingsService(
        settings: const AppSettings(
          bettercapNmapAssistLevel: NmapAssistLevel.deepNames,
        ),
      );
      final harness = _harness(settings: settings);

      await _startEngine(harness, hosts: _hosts(2));
      await pumpEventQueue();

      expect(harness.cubit.state.hosts.length, 2);
      expect(harness.cubit.state.error, isNull);
    });

    test('does not run before the engine is ready', () async {
      final assist = FakeBettercapNmapAssistService();
      final harness = _harness(assist: assist);
      harness.engine.listInterfacesOutput =
          const ListBettercapInterfacesSuccess([_eth0]);

      await harness.cubit.initialize();
      await harness.cubit.refreshHosts(force: true);
      await pumpEventQueue();

      expect(assist.runCalls, 0);
    });

    test('does not run without an IPv4 interface', () async {
      final assist = FakeBettercapNmapAssistService();
      final harness = _harness(assist: assist);
      harness.engine.listInterfacesOutput =
          const ListBettercapInterfacesSuccess([
            BettercapInterface(
              name: 'eth0',
              ipv4: '',
              prefixLength: 0,
              mac: 'b8:27:eb:12:34:56',
              isDefault: true,
            ),
          ]);
      harness.engine.startOutput = StartBettercapEngineSuccess(
        buildBettercapEngine(
          events: harness.events.stream,
          notices: harness.notices.stream,
        ),
      );

      await harness.cubit.initialize();
      await harness.cubit.startEngine();
      await pumpEventQueue();

      expect(assist.runCalls, 0);
    });

    test('the default interval throttles repeated refreshes', () async {
      final assist = FakeBettercapNmapAssistService();
      final harness = _harness(assist: assist);

      await _startEngine(harness);
      await pumpEventQueue();
      await harness.cubit.refreshHosts(force: true);
      await pumpEventQueue();

      expect(assist.runCalls, 1);
    });

    test('a zero interval allows a call on every refresh', () async {
      final assist = FakeBettercapNmapAssistService();
      final harness = _harness(
        assist: assist,
        nmapAssistInterval: Duration.zero,
      );

      await _startEngine(harness);
      await pumpEventQueue();
      await harness.cubit.refreshHosts(force: true);
      await pumpEventQueue();

      expect(assist.runCalls, 2);
    });

    test(
      'success fills only missing fields and adds nmap-only hosts',
      () async {
        final assist = FakeBettercapNmapAssistService()
          ..completer = Completer<RunNmapAssistOutput>();
        final harness = _harness(assist: assist);
        const native = BettercapHost(
          mac: 'aa:bb:cc:dd:ee:01',
          ipv4: '192.168.1.20',
          alias: 'nas',
          meta: {'role': 'storage'},
        );

        await _startEngine(harness, hosts: [native]);
        final before = harness.cubit.state.hostsRevision;
        expect(before, 1);
        expect(assist.runCalls, 1);

        assist.completer!.complete(
          const RunNmapAssistSuccess([
            NmapAssistSuggestion(
              mac: 'aa:bb:cc:dd:ee:01',
              ipv4: '192.168.1.20',
              hostname: 'impresora',
              vendor: 'HP',
            ),
            suggestion,
          ]),
        );
        await pumpEventQueue();

        final hosts = harness.cubit.state.hosts;
        final merged = hosts.firstWhere(
          (host) => host.mac == 'aa:bb:cc:dd:ee:01',
        );
        expect(merged.hostname, 'impresora');
        expect(merged.vendor, 'HP');
        expect(merged.alias, 'nas');
        expect(merged.meta, {'role': 'storage'});
        expect(hosts.map((host) => host.mac), contains(suggestion.mac));
        expect(harness.cubit.state.hostsRevision, before + 1);
      },
    );

    test('success keeps an existing hostname', () async {
      final assist = FakeBettercapNmapAssistService()
        ..completer = Completer<RunNmapAssistOutput>();
      final harness = _harness(assist: assist);
      const native = BettercapHost(
        mac: 'aa:bb:cc:dd:ee:01',
        ipv4: '192.168.1.20',
        hostname: 'router',
      );

      await _startEngine(harness, hosts: [native]);
      assist.completer!.complete(
        const RunNmapAssistSuccess([
          NmapAssistSuggestion(
            mac: 'aa:bb:cc:dd:ee:01',
            hostname: 'otro',
            vendor: 'TP-Link',
          ),
        ]),
      );
      await pumpEventQueue();

      final host = harness.cubit.state.hosts.single;
      expect(host.hostname, 'router');
      expect(host.vendor, 'TP-Link');
    });

    test('a later success removes hosts missing from the overlay', () async {
      final assist = FakeBettercapNmapAssistService()
        ..output = const RunNmapAssistSuccess([suggestion]);
      final harness = _harness(
        assist: assist,
        nmapAssistInterval: Duration.zero,
      );

      await _startEngine(harness);
      await pumpEventQueue();
      expect(
        harness.cubit.state.hosts.map((host) => host.mac),
        contains(suggestion.mac),
      );

      assist.output = const RunNmapAssistSuccess([]);
      await harness.cubit.refreshHosts(force: true);
      await pumpEventQueue();

      expect(harness.cubit.state.hosts, isEmpty);
    });

    test(
      'an nmap-only host is selectable and pruned when it disappears',
      () async {
        final assist = FakeBettercapNmapAssistService()
          ..output = const RunNmapAssistSuccess([suggestion]);
        final harness = _harness(
          assist: assist,
          nmapAssistInterval: Duration.zero,
        );

        await _startEngine(harness);
        await pumpEventQueue();
        harness.cubit.deselectAllTargets();
        harness.cubit.toggleTarget(suggestion.mac);
        expect(harness.cubit.state.allTargets, isFalse);
        expect(harness.cubit.state.targetMacs, contains(suggestion.mac));

        await harness.cubit.refreshHosts(force: true);
        await pumpEventQueue();
        expect(harness.cubit.state.targetMacs, contains(suggestion.mac));

        assist.output = const RunNmapAssistSuccess([]);
        await harness.cubit.refreshHosts(force: true);
        await pumpEventQueue();

        expect(harness.cubit.state.hosts.map((host) => host.mac), isEmpty);
        expect(harness.cubit.state.targetMacs, isEmpty);
      },
    );

    test('a failure warns once and keeps discovery alive', () async {
      final assist = FakeBettercapNmapAssistService()
        ..output = const RunNmapAssistFailed(
          InvalidOperation('nmap_assist_failed'),
        );
      final harness = _harness(
        assist: assist,
        nmapAssistInterval: Duration.zero,
      );

      await _startEngine(harness);
      await pumpEventQueue();

      expect(harness.cubit.state.notice, 'Ayuda Nmap no disponible');
      expect(harness.cubit.state.hostsError, isNull);
      expect(assist.runCalls, 1);
      expect(harness.engine.pendingDiscoveries, 1);

      harness.engine.completeDiscovery(
        const DiscoverBettercapHostsSuccess(BettercapDiscoveryReport()),
      );
      await pumpEventQueue(times: 20);
      expect(harness.engine.discoverCalls, 2);

      harness.cubit.clearNotice();
      await harness.cubit.refreshHosts(force: true);
      await pumpEventQueue();

      expect(assist.runCalls, 1);
      expect(harness.cubit.state.notice, isNull);
    });

    test('stopEngine cancels the assist and ignores a late result', () async {
      final assist = FakeBettercapNmapAssistService()
        ..completer = Completer<RunNmapAssistOutput>();
      final harness = _harness(assist: assist);

      await _startEngine(harness);
      await pumpEventQueue();
      final before = harness.cubit.state.hosts;

      await harness.cubit.stopEngine();
      expect(assist.cancelCalls, 1);

      assist.completer!.complete(const RunNmapAssistSuccess([suggestion]));
      await pumpEventQueue();

      expect(harness.cubit.state.hosts, before);
    });

    test('process exit cancels the assist and ignores a late result', () async {
      final assist = FakeBettercapNmapAssistService()
        ..completer = Completer<RunNmapAssistOutput>();
      final harness = _harness(assist: assist);

      await _startEngine(harness);
      await pumpEventQueue();
      final before = harness.cubit.state.hosts;

      await _notice(harness, const BettercapProcessExited(1));
      expect(assist.cancelCalls, 1);

      assist.completer!.complete(const RunNmapAssistSuccess([suggestion]));
      await pumpEventQueue();

      expect(harness.cubit.state.hosts, before);
    });

    test('close cancels the assist', () async {
      final assist = FakeBettercapNmapAssistService()
        ..completer = Completer<RunNmapAssistOutput>();
      final harness = _harness(assist: assist);

      await _startEngine(harness);
      await pumpEventQueue();

      await harness.cubit.close();

      expect(assist.cancelCalls, 1);
    });

    test('selectInterface cancels the assist', () async {
      final assist = FakeBettercapNmapAssistService()
        ..completer = Completer<RunNmapAssistOutput>();
      final harness = _harness(assist: assist);

      await _startEngine(harness);
      await pumpEventQueue();

      harness.cubit.selectInterface('wlan0');

      expect(assist.cancelCalls, 1);
    });

    test('the assist does not change hostsLoading', () async {
      final assist = FakeBettercapNmapAssistService()
        ..completer = Completer<RunNmapAssistOutput>();
      final harness = _harness(assist: assist);

      await _startEngine(harness);
      await pumpEventQueue();
      expect(harness.cubit.state.hostsLoading, isTrue);

      assist.completer!.complete(const RunNmapAssistSuccess([suggestion]));
      await pumpEventQueue();

      expect(harness.cubit.state.hostsLoading, isTrue);
      expect(harness.cubit.state.hosts.single.mac, suggestion.mac);
    });

    group('refreshOperatorSettings', () {
      test('applies a new level on the next assist', () async {
        final settings = FakeBettercapSettingsService();
        final assist = FakeBettercapNmapAssistService();
        final harness = _harness(
          settings: settings,
          assist: assist,
          nmapAssistInterval: Duration.zero,
        );

        await _startEngine(harness);
        await pumpEventQueue();
        expect(assist.runCalls, 1);
        expect(assist.lastInput?.level, NmapAssistLevel.pingSweep.value);

        settings.settings = const AppSettings(
          bettercapNmapAssistLevel: NmapAssistLevel.deepNames,
        );
        await harness.cubit.refreshOperatorSettings();
        await pumpEventQueue();

        expect(assist.runCalls, 2);
        expect(assist.lastInput?.level, NmapAssistLevel.deepNames.value);
      });

      test(
        'level off cancels, removes the overlay and prunes targets',
        () async {
          final settings = FakeBettercapSettingsService();
          final assist = FakeBettercapNmapAssistService()
            ..output = const RunNmapAssistSuccess([suggestion]);
          final harness = _harness(
            settings: settings,
            assist: assist,
            nmapAssistInterval: Duration.zero,
          );

          await _startEngine(harness);
          await pumpEventQueue();
          expect(
            harness.cubit.state.hosts.map((host) => host.mac),
            contains(suggestion.mac),
          );
          harness.cubit.deselectAllTargets();
          harness.cubit.toggleTarget(suggestion.mac);
          expect(harness.cubit.state.allTargets, isFalse);
          expect(harness.cubit.state.targetMacs, contains(suggestion.mac));

          settings.settings = const AppSettings(
            bettercapNmapAssistLevel: NmapAssistLevel.off,
          );
          await harness.cubit.refreshOperatorSettings();
          await pumpEventQueue();

          expect(assist.cancelCalls, 1);
          expect(assist.runCalls, 1);
          expect(harness.cubit.state.hosts, isEmpty);
          expect(harness.cubit.state.targetMacs, isEmpty);
        },
      );

      test('an unchanged level neither cancels nor relaunches', () async {
        final settings = FakeBettercapSettingsService(
          settings: const AppSettings(
            bettercapNmapAssistLevel: NmapAssistLevel.deepNames,
          ),
        );
        final assist = FakeBettercapNmapAssistService();
        final harness = _harness(
          settings: settings,
          assist: assist,
          nmapAssistInterval: Duration.zero,
        );

        await _startEngine(harness);
        await pumpEventQueue();
        final runCalls = assist.runCalls;
        final cancelCalls = assist.cancelCalls;
        final hosts = harness.cubit.state.hosts;
        final revision = harness.cubit.state.hostsRevision;

        await harness.cubit.refreshOperatorSettings();
        await pumpEventQueue();

        expect(assist.runCalls, runCalls);
        expect(assist.cancelCalls, cancelCalls);
        expect(harness.cubit.state.hosts, hosts);
        expect(harness.cubit.state.hostsRevision, revision);
      });

      test('a failed settings load keeps the current level', () async {
        final settings = FakeBettercapSettingsService()
          ..loadOutput = const LoadSettingsFailed(
            InvalidOperation('settings_unavailable'),
          );
        final assist = FakeBettercapNmapAssistService();
        final harness = _harness(
          settings: settings,
          assist: assist,
          nmapAssistInterval: Duration.zero,
        );

        await _startEngine(harness);
        await pumpEventQueue();
        expect(assist.lastInput?.level, NmapAssistLevel.defaultLevel.value);
        final runCalls = assist.runCalls;
        final cancelCalls = assist.cancelCalls;

        await harness.cubit.refreshOperatorSettings();
        await pumpEventQueue();
        expect(assist.runCalls, runCalls);
        expect(assist.cancelCalls, cancelCalls);

        await harness.cubit.refreshHosts(force: true);
        await pumpEventQueue();
        expect(assist.lastInput?.level, NmapAssistLevel.defaultLevel.value);
      });

      test('without a settings service it is a no-op', () async {
        final assist = FakeBettercapNmapAssistService();
        final harness = _harness(
          assist: assist,
          nmapAssistInterval: Duration.zero,
        );

        await _startEngine(harness);
        await pumpEventQueue();
        final runCalls = assist.runCalls;
        final cancelCalls = assist.cancelCalls;

        await harness.cubit.refreshOperatorSettings();
        await pumpEventQueue();

        expect(assist.runCalls, runCalls);
        expect(assist.cancelCalls, cancelCalls);
        expect(harness.cubit.state.error, isNull);
      });

      test('after close it does not touch the settings service', () async {
        final settings = FakeBettercapSettingsService();
        final harness = _harness(settings: settings);
        await harness.cubit.initialize();
        await harness.cubit.close();
        final loadCalls = settings.loadCalls;

        await harness.cubit.refreshOperatorSettings();

        expect(settings.loadCalls, loadCalls);
      });
    });
  });

  group('lifecycle', () {
    test('close cancels subscriptions and timers without emitting', () async {
      final harness = _harness();
      await _startEngine(harness);
      await _deliver(harness, [_event(1)]);
      expect(harness.timers.lastFor(_batchWindow), isNotNull);

      await harness.cubit.close();
      final closed = harness.cubit.state;

      harness.events.add(_event(2));
      await pumpEventQueue();
      harness.timers.fireFor(_batchWindow);
      await pumpEventQueue();

      expect(harness.cubit.state, closed);
      expect(harness.timers.created.where((timer) => timer.isActive), isEmpty);
    });

    test('disposeResources stops batching without closing the cubit', () async {
      final harness = _harness();
      await _startEngine(harness);
      await _deliver(harness, [_event(1)]);

      harness.cubit.disposeResources();
      harness.timers.fireFor(_batchWindow);
      await pumpEventQueue();

      expect(harness.cubit.state.events, isEmpty);
      expect(harness.cubit.isClosed, isFalse);
    });
  });
}
