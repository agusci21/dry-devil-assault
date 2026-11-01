import 'dart:async';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/integrations/bettercap/i_bettercap_api_client.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_commands.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_engine_phase.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_event.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_execution.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_stop_report.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_technique.dart';
import 'package:dry_devil/modules/bettercap/repositories/bettercap_engine/bettercap_plan_runner.dart';
import 'package:flutter_test/flutter_test.dart';

import '../entities/bettercap_fixtures.dart';
import 'bettercap_engine_test_fakes.dart';

void main() {
  late FakeApiClient api;
  late FakeEventExporter exporter;
  late FakeRunRecorder recorder;
  late FakeTimerFactory timers;
  late List<BettercapStopReason> autoStops;
  late DateTime now;

  BettercapPlanRunner buildRunner() {
    return BettercapPlanRunner(
      apiClient: api,
      exporter: exporter,
      recorder: recorder,
      clock: () => now,
      timerFactory: timers.create,
      onAutoStop: (reason) async {
        autoStops.add(reason);
        return Success(BettercapStopReport(reason: reason, restored: true));
      },
    );
  }

  setUp(() {
    api = FakeApiClient();
    exporter = FakeEventExporter();
    recorder = FakeRunRecorder();
    timers = FakeTimerFactory();
    autoStops = <BettercapStopReason>[];
    now = DateTime(2026, 10, 30, 12);
  });

  test(
    'arranca en el orden exacto del builder y programa la auto-parada',
    () async {
      final plan = testPlan(
        techniques: {
          BettercapTechnique.arpSpoof,
          BettercapTechnique.netSniff,
          BettercapTechnique.dnsSpoof,
          BettercapTechnique.httpProxy,
          BettercapTechnique.httpsProxy,
        },
        durationMinutes: 7,
      );
      final runner = buildRunner();

      final result = await runner.start(plan);

      expect(result, isA<Success<BettercapExecution>>());
      expect(api.commands, BettercapCommandBuilder.buildStart(plan));
      expect(
        api.commands.first,
        BettercapCommandBuilder.buildTargets(plan).single,
      );
      expect(api.commands.first, startsWith('set targets '));
      final execution = result.valueOrNull!;
      expect(execution.runningModules, isNot(contains('targets')));
      expect(
        execution.modules.map((module) => module.name),
        isNot(contains('targets')),
      );
      expect(runner.activePlan, plan);
      expect(timers.timers.single.duration, const Duration(minutes: 7));
      expect(recorder.runs, isEmpty);
    },
  );

  test(
    'hace rollback si un módulo falla y registra el arranque fallido',
    () async {
      final plan = testPlan(techniques: {BettercapTechnique.arpSpoof});
      api.failCommands.add('arp.spoof on');
      final runner = buildRunner();

      final result = await runner.start(plan);

      expect(result, isA<Failure<BettercapExecution>>());
      final error = result.errorOrNull;
      expect(error, isA<CouldNotExecute>());
      expect(error!.code, 'bettercap_module_start_failed');
      expect(error.message, contains('arp.spoof'));

      final stopCommands = BettercapCommandBuilder.buildStop(plan);
      expect(
        api.commands.sublist(api.commands.length - stopCommands.length),
        stopCommands,
      );
      expect(recorder.runs, hasLength(1));
      expect(recorder.runs.single.result, BettercapRunResult.failed);
    },
  );

  test(
    'el fallo de set targets hace rollback sin marcar un módulo inexistente',
    () async {
      final plan = testPlan(techniques: {BettercapTechnique.arpSpoof});
      final targetsCommand = BettercapCommandBuilder.buildTargets(plan).single;
      api.failCommands.add(targetsCommand);
      final runner = buildRunner();

      final result = await runner.start(plan);

      expect(result, isA<Failure<BettercapExecution>>());
      expect(result.errorOrNull!.code, 'bettercap_module_start_failed');
      expect(
        (result.errorOrNull! as CouldNotExecute).details,
        startsWith('targets:'),
      );
      expect(runner.activeExecution, isNull);
      expect(runner.activePlan, isNull);

      final stopCommands = BettercapCommandBuilder.buildStop(plan);
      expect(
        api.commands.sublist(api.commands.length - stopCommands.length),
        stopCommands,
      );
      expect(api.commands, isNot(contains('net.recon on')));
      expect(recorder.runs.single.result, BettercapRunResult.failed);
      expect(recorder.runs.single.techniques, plan.techniques);
    },
  );

  test('sin IPs no envía set targets ni lo agrega a los módulos', () async {
    final plan = testPlan(
      targets: const [],
      techniques: {BettercapTechnique.arpSpoof},
    );
    final runner = buildRunner();

    final result = await runner.start(plan);

    expect(BettercapCommandBuilder.buildTargets(plan), isEmpty);
    expect(result, isA<Success<BettercapExecution>>());
    expect(api.commands.first, 'net.recon on');
    expect(
      api.commands.where((command) => command.startsWith('set targets')),
      isEmpty,
    );
    final execution = result.valueOrNull!;
    expect(execution.runningModules, isNot(contains('targets')));
    expect(execution.modules.map((module) => module.name), <String>[
      'net.recon',
      'net.probe',
      'arp.spoof',
    ]);
  });

  test('stop es idempotente y persiste una sola vez', () async {
    final plan = testPlan(techniques: {BettercapTechnique.arpSpoof});
    final runner = buildRunner();
    await runner.start(plan);

    final first = await runner.stop(BettercapStopReason.manual);
    final commandCount = api.commands.length;
    final second = await runner.stop(BettercapStopReason.manual);

    expect(first, isA<Success<BettercapStopReport>>());
    expect(second, isA<Success<BettercapStopReport>>());
    expect(api.commands.length, commandCount);
    expect(recorder.runs, hasLength(1));
    expect(recorder.runs.single.reason, BettercapStopReason.manual);
    expect(recorder.runs.single.result, BettercapRunResult.stopped);
    expect(runner.activePlan, isNull);
  });

  test('el temporizador dispara el callback de auto-parada', () async {
    final plan = testPlan(techniques: {BettercapTechnique.arpSpoof});
    final runner = buildRunner();
    await runner.start(plan);

    timers.timers.single.fire();
    await Future<void>.delayed(Duration.zero);

    expect(autoStops, [BettercapStopReason.timeout]);
    expect(timers.hasActive, isFalse);
  });

  test('exporta eventos y refleja la ruta en el run', () async {
    final plan = testPlan(
      techniques: {BettercapTechnique.arpSpoof},
      exportEvents: true,
    );
    final runner = buildRunner();
    await runner.start(plan);

    expect(exporter.openCalls, 1);
    expect(exporter.lastRunId, plan.id);

    runner.addEvent(
      BettercapEvent(
        seq: 1,
        tag: 'endpoint.new',
        time: DateTime(2026, 10, 30, 12, 0, 1),
        rawJson: '{"tag":"endpoint.new"}',
      ),
    );

    expect(exporter.handle.added, ['{"tag":"endpoint.new"}']);
    await runner.stop(BettercapStopReason.manual);

    expect(exporter.handle.closeCalls, 1);
    expect(recorder.runs.single.exportPath, exporter.handle.path);
    expect(recorder.runs.single.eventCounts['endpoint.new'], 1);
  });

  test('registra engineLost aunque la API ya no responda', () async {
    final plan = testPlan(techniques: {BettercapTechnique.arpSpoof});
    final runner = buildRunner();
    await runner.start(plan);
    api.postHandler = (_) => const BettercapApiError(
      BettercapApiErrorKind.connection,
      message: 'motor caído',
    );

    final result = await runner.stop(BettercapStopReason.engineLost);

    expect(result, isA<Success<BettercapStopReport>>());
    expect(recorder.runs, hasLength(1));
    expect(recorder.runs.single.reason, BettercapStopReason.engineLost);
    expect(recorder.runs.single.result, BettercapRunResult.failed);
  });

  test('rechaza un segundo arranque simultáneo', () async {
    final plan = testPlan(techniques: {BettercapTechnique.arpSpoof});
    final runner = buildRunner();
    await runner.start(plan);

    final result = await runner.start(plan);

    expect(result, isA<Failure<BettercapExecution>>());
    expect(result.errorOrNull!.code, 'plan_already_running');
  });

  test('expone la ejecución activa y la limpia al parar', () async {
    final plan = testPlan(techniques: {BettercapTechnique.arpSpoof});
    final runner = buildRunner();
    expect(runner.activeExecution, isNull);

    await runner.start(plan);

    expect(runner.activeExecution!.plan, plan);
    expect(runner.activeExecution!.runningModules, contains('arp.spoof'));

    await runner.stop(BettercapStopReason.manual);

    expect(runner.activeExecution, isNull);
  });

  test('stop sin ejecución devuelve un reporte sin runId', () async {
    final runner = buildRunner();

    final result = await runner.stop(BettercapStopReason.engineLost);

    expect(result, isA<Success<BettercapStopReport>>());
    expect(result.valueOrNull!.reason, BettercapStopReason.engineLost);
    expect(result.valueOrNull!.runId, isNull);
    expect(result.valueOrNull!.restored, isTrue);
  });

  test('un stop concurrente devuelve el reporte por defecto', () async {
    final plan = testPlan(techniques: {BettercapTechnique.arpSpoof});
    final runner = buildRunner();
    await runner.start(plan);
    final gate = Completer<void>();
    api.postHandler = (command) async {
      await gate.future;
      return const BettercapApiOk(<String, Object?>{'success': true});
    };

    final first = runner.stop(BettercapStopReason.manual);
    await Future<void>.delayed(Duration.zero);
    final second = await runner.stop(BettercapStopReason.timeout);

    expect(second.valueOrNull!.reason, BettercapStopReason.timeout);
    expect(second.valueOrNull!.runId, plan.id);
    expect(second.valueOrNull!.restored, isTrue);

    gate.complete();
    expect((await first).valueOrNull!.reason, BettercapStopReason.manual);
  });

  test('un success:false con mensaje falla el arranque', () async {
    final plan = testPlan(techniques: {BettercapTechnique.arpSpoof});
    api.postHandler = (command) {
      if (command == 'arp.spoof on') {
        return const BettercapApiOk(<String, Object?>{
          'success': false,
          'msg': 'boom',
        });
      }
      return const BettercapApiOk(<String, Object?>{'success': true});
    };
    final runner = buildRunner();

    final result = await runner.start(plan);

    expect(result, isA<Failure<BettercapExecution>>());
    expect((result.errorOrNull! as CouldNotExecute).details, 'arp.spoof: boom');
    expect(recorder.runs.single.errorCode, 'bettercap_module_start_failed');
  });

  test('un success:false sin mensaje usa el texto por defecto', () async {
    final plan = testPlan(techniques: {BettercapTechnique.arpSpoof});
    api.postHandler = (command) {
      if (command == 'arp.spoof on') {
        return const BettercapApiOk(<String, Object?>{'success': false});
      }
      return const BettercapApiOk(<String, Object?>{'success': true});
    };
    final runner = buildRunner();

    final result = await runner.start(plan);

    expect(
      (result.errorOrNull! as CouldNotExecute).details,
      'arp.spoof: comando fallido',
    );
  });

  test('un fallo del exportador no aborta el plan', () async {
    final plan = testPlan(
      techniques: {BettercapTechnique.arpSpoof},
      exportEvents: true,
    );
    exporter.openError = const GenericError();
    final runner = buildRunner();

    final started = await runner.start(plan);
    final report = await runner.stop(BettercapStopReason.manual);

    expect(started, isA<Success<BettercapExecution>>());
    expect(exporter.openCalls, 1);
    expect(report.valueOrNull!.restored, isTrue);
    expect(recorder.runs.single.exportPath, isNull);
  });
}
