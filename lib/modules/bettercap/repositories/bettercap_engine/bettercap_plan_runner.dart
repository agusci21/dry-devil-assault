import 'dart:async';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/integrations/bettercap/i_bettercap_api_client.dart';
import 'package:dry_devil/integrations/bettercap/i_bettercap_event_exporter.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_commands.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_engine_phase.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_event.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_execution.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_plan.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_run.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_stop_report.dart';
import 'package:dry_devil/modules/bettercap/repositories/bettercap_engine/bettercap_engine_support.dart';
import 'package:dry_devil/modules/bettercap/repositories/bettercap_engine/i_bettercap_plan_runner.dart';
import 'package:dry_devil/modules/bettercap/repositories/bettercap_engine/i_bettercap_run_recorder.dart';

/// Ejecuta un plan contra un cliente API ya conectado.
///
/// El runner no conoce el proceso ni la UI: envía comandos, mantiene el
/// snapshot de la ejecución y delega la auto-parada en [onAutoStop] para que el
/// repositorio del motor aplique la parada y emita su aviso.
final class BettercapPlanRunner implements IBettercapPlanRunner {
  BettercapPlanRunner({
    required IBettercapApiClient apiClient,
    required Future<Result<BettercapStopReport>> Function(
      BettercapStopReason reason,
    )
    onAutoStop,
    IBettercapEventExporter? exporter,
    IBettercapRunRecorder? recorder,
    String exportDirectory = BettercapCommandBuilder.captureDir,
    BettercapClock? clock,
    BettercapTimerFactory? timerFactory,
  }) : _apiClient = apiClient,
       _onAutoStop = onAutoStop,
       _exporter = exporter,
       _recorder = recorder,
       _exportDirectory = exportDirectory,
       _clock = clock ?? defaultBettercapClock,
       _timerFactory = timerFactory ?? defaultBettercapTimer;

  final IBettercapApiClient _apiClient;
  final Future<Result<BettercapStopReport>> Function(BettercapStopReason reason)
  _onAutoStop;
  final IBettercapEventExporter? _exporter;
  final IBettercapRunRecorder? _recorder;
  final String _exportDirectory;
  final BettercapClock _clock;
  final BettercapTimerFactory _timerFactory;

  BettercapExecution? _active;
  BettercapTimer? _autoStopTimer;
  IBettercapEventExporterHandle? _exportHandle;
  BettercapStopReport? _lastReport;
  final Map<String, int> _eventCounts = <String, int>{};
  bool _persisted = false;
  bool _stopping = false;

  @override
  BettercapPlan? get activePlan => _active?.plan;

  @override
  BettercapExecution? get activeExecution => _active;

  @override
  Future<Result<BettercapExecution>> start(BettercapPlan plan) async {
    if (_active != null || _stopping) {
      return const Failure<BettercapExecution>(
        InvalidOperation('plan_already_running'),
      );
    }

    _persisted = false;
    _eventCounts.clear();

    final builder = BettercapCommandBuilder(plan);
    final groups = _buildGroups(plan);
    final attempted = <BettercapModuleState>[];

    for (final group in groups) {
      for (final command in group.commands) {
        final error = await _execute(command);
        if (error == null) continue;

        await _runStopCommands(builder.stopCommands);
        const code = 'bettercap_module_start_failed';
        await _recordFailedStart(plan, code);
        return Failure<BettercapExecution>(
          CouldNotExecute(code, details: '${group.name}: $error'),
        );
      }
      if (group.tracked) {
        attempted.add(BettercapModuleState(name: group.name, running: true));
      }
    }

    final execution = BettercapExecution(
      plan: plan,
      startedAt: _clock(),
      modules: List.unmodifiable(attempted),
    );
    _active = execution;

    await _openExporter(plan);
    _startAutoStop(plan);
    return Success(execution);
  }

  @override
  Future<Result<BettercapStopReport>> stop(BettercapStopReason reason) async {
    if (_stopping) {
      return Success(
        _lastReport ??
            BettercapStopReport(
              reason: reason,
              restored: true,
              runId: _active?.plan.id,
            ),
      );
    }

    final execution = _active;
    if (execution == null) {
      return Success(
        _lastReport ??
            BettercapStopReport(reason: reason, restored: true, runId: null),
      );
    }

    _stopping = true;
    try {
      _autoStopTimer?.cancel();
      _autoStopTimer = null;

      final failures = await _runStopCommands(
        BettercapCommandBuilder(execution.plan).stopCommands,
      );

      final exportPath = _exportHandle?.path;
      await _closeExporter();

      final run = BettercapRun(
        id: execution.plan.id,
        startedAt: execution.startedAt,
        endedAt: _clock(),
        interfaceName: execution.plan.interfaceName,
        targets: execution.plan.targets,
        techniques: execution.plan.techniques,
        durationSeconds: _durationSeconds(execution.startedAt),
        reason: reason,
        result: failures.isEmpty
            ? BettercapRunResult.stopped
            : BettercapRunResult.failed,
        eventCounts: Map.unmodifiable(_eventCounts),
        exportPath: exportPath,
        errorCode: failures.isEmpty ? null : 'bettercap_stop_failed',
      );
      await _persist(run);

      final report = BettercapStopReport(
        reason: reason,
        restored: failures.isEmpty,
        failures: List.unmodifiable(failures),
        runId: execution.plan.id,
      );
      _lastReport = report;
      _active = null;
      return Success(report);
    } finally {
      _stopping = false;
    }
  }

  @override
  void addEvent(BettercapEvent event) {
    final tag = event.tag.isEmpty ? event.displayTag : event.tag;
    _eventCounts[tag] = (_eventCounts[tag] ?? 0) + 1;
    _exportHandle?.add(event.rawJson);
  }

  List<_ModuleCommands> _buildGroups(BettercapPlan plan) {
    final targets = BettercapCommandBuilder.buildTargets(plan);
    return [
      if (targets.isNotEmpty)
        _ModuleCommands('targets', targets, tracked: false),
      const _ModuleCommands('net.recon', ['net.recon on']),
      const _ModuleCommands('net.probe', ['net.probe on']),
      for (final technique in plan.orderedTechniques)
        _ModuleCommands(
          technique.id,
          BettercapCommandBuilder.buildTechniqueCommands(plan, technique),
        ),
    ];
  }

  Future<String?> _execute(String command) async {
    final sanitized = BettercapCommandBuilder.sanitize(command);
    if (sanitized == null) return 'comando rechazado';

    final result = await _apiClient.postCommand(sanitized);
    if (result is BettercapApiOk) {
      final body = result.body;
      if (body is Map && body['success'] == false) {
        final message = body['msg']?.toString() ?? '';
        if (_isAlreadyRunning(message)) return null;
        return message.isEmpty ? 'comando fallido' : message;
      }
      return null;
    }
    if (result is BettercapApiError) {
      if (result.kind == BettercapApiErrorKind.badRequest &&
          _isAlreadyRunning(result.message)) {
        return null;
      }
      if (result.kind == BettercapApiErrorKind.unauthorized) {
        return 'unauthorized';
      }
      return result.message.isEmpty ? result.kind.name : result.message;
    }
    return 'comando fallido';
  }

  Future<List<String>> _runStopCommands(List<String> commands) async {
    final failures = <String>[];
    for (final command in commands) {
      final error = await _execute(command);
      if (error == null || _isNotRunning(error)) continue;
      failures.add('$command: $error');
    }
    return failures;
  }

  static bool _isAlreadyRunning(String message) {
    final text = message.toLowerCase();
    return text.contains('already running') ||
        text.contains('already started') ||
        text.contains('ya está en ejecución');
  }

  static bool _isNotRunning(String message) {
    final text = message.toLowerCase();
    return text.contains('not running') ||
        text.contains('not active') ||
        text.contains('not started') ||
        text.contains('no está en ejecución');
  }

  void _startAutoStop(BettercapPlan plan) {
    _autoStopTimer?.cancel();
    // `0` significa sin límite: el ataque dura hasta que el operador lo pare.
    if (plan.durationMinutes <= 0) return;
    _autoStopTimer = _timerFactory(Duration(minutes: plan.durationMinutes), () {
      unawaited(_triggerAutoStop());
    });
  }

  Future<void> _triggerAutoStop() async {
    if (_active == null || _stopping) return;
    await _onAutoStop(BettercapStopReason.timeout);
  }

  Future<void> _openExporter(BettercapPlan plan) async {
    final exporter = _exporter;
    if (!plan.exportEvents || exporter == null) return;

    final result = await exporter.open(
      runId: plan.id,
      directory: _exportDirectory,
    );
    result.fold(
      onSuccess: (handle) {
        _exportHandle = handle;
      },
      // La exportación es best-effort: su fallo no aborta el plan.
      onFailure: (_) {},
    );
  }

  Future<void> _closeExporter() async {
    final handle = _exportHandle;
    _exportHandle = null;
    if (handle == null) return;
    try {
      await handle.flush();
    } catch (_) {
      // Best-effort.
    }
    try {
      await handle.close();
    } catch (_) {
      // Best-effort.
    }
  }

  int _durationSeconds(DateTime startedAt) {
    final seconds = _clock().difference(startedAt).inSeconds;
    return seconds < 0 ? 0 : seconds;
  }

  Future<void> _persist(BettercapRun run) async {
    if (_persisted) return;
    _persisted = true;
    final recorder = _recorder;
    if (recorder == null) return;
    await recorder.record(run);
  }

  Future<void> _recordFailedStart(BettercapPlan plan, String errorCode) async {
    if (_persisted) return;
    final now = _clock();
    final run = BettercapRun(
      id: plan.id,
      startedAt: now,
      endedAt: now,
      interfaceName: plan.interfaceName,
      targets: plan.targets,
      techniques: plan.techniques,
      durationSeconds: 0,
      reason: BettercapStopReason.failed,
      result: BettercapRunResult.failed,
      eventCounts: const {},
      errorCode: errorCode,
    );
    await _persist(run);
  }
}

/// Comandos de un módulo, en el orden exacto en que se envían.
final class _ModuleCommands {
  const _ModuleCommands(this.name, this.commands, {this.tracked = true});

  final String name;
  final List<String> commands;

  /// Si el grupo cuenta como módulo intentado en la ejecución.
  ///
  /// `set targets` se envía antes del setup pero no es un módulo: no debe
  /// aparecer en `attempted` ni en los chips de módulos.
  final bool tracked;
}
