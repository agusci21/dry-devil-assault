import 'dart:async';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/dos/entities/dos_capabilities.dart';
import 'package:dry_devil/modules/dos/entities/dos_family.dart';
import 'package:dry_devil/modules/dos/entities/dos_run_config.dart';
import 'package:dry_devil/modules/dos/entities/dos_run_record.dart';
import 'package:dry_devil/modules/dos/entities/dos_session.dart';
import 'package:dry_devil/modules/dos/entities/dos_technique_spec.dart';
import 'package:dry_devil/modules/dos/services/catalog/dos_technique_catalog.dart';
import 'package:dry_devil/modules/dos/services/i_dos_service.dart';
import 'package:dry_devil/modules/dos/services/input_output/check_dos_capabilities/check_dos_capabilities_input.dart';
import 'package:dry_devil/modules/dos/services/input_output/check_dos_capabilities/check_dos_capabilities_output.dart';
import 'package:dry_devil/modules/dos/services/input_output/start_dos_attack/start_dos_attack_input.dart';
import 'package:dry_devil/modules/dos/services/input_output/start_dos_attack/start_dos_attack_output.dart';
import 'package:dry_devil/modules/dos/services/input_output/stop_dos_attack/stop_dos_attack_input.dart';
import 'package:dry_devil/modules/dos/services/input_output/stop_dos_attack/stop_dos_attack_output.dart';

/// In-memory simulation of the future process-backed DoS service.
///
/// It exercises the full UI flow without root, binaries or processes: a run
/// lasts 12 seconds, streams realistic (but explicitly simulated) log lines and
/// then completes on its own. No payload is ever logged or stored.
final class MockDosService implements IDosService {
  MockDosService({DosTechniqueCatalog catalog = const DosTechniqueCatalog()})
    : _catalog = catalog;

  static const int _maxHistory = 50;
  static const int _mockPid = 4242;
  static const Duration _logInterval = Duration(milliseconds: 500);
  static const Duration _autoFinishAfter = Duration(seconds: 12);
  static const Duration _stopDelay = Duration(milliseconds: 250);

  final DosTechniqueCatalog _catalog;
  final StreamController<DosSessionEvent> _events =
      StreamController<DosSessionEvent>.broadcast();
  final List<DosRunRecord> _history = [];

  DosSession? _activeSession;
  Timer? _logTimer;
  Timer? _finishTimer;
  Timer? _stopTimer;

  @override
  Stream<DosSessionEvent> get events => _events.stream;

  @override
  DosSession? get activeSession => _activeSession;

  @override
  Future<CheckDosCapabilitiesOutput> checkCapabilities(
    CheckDosCapabilitiesInput input,
  ) async {
    final session = _activeSession;
    return CheckDosCapabilitiesSuccess(
      DosCapabilities(
        isRoot: true,
        tools: const {
          DosToolId.hping3: DosToolStatus(
            toolId: DosToolId.hping3,
            installed: true,
            version: 'hping3 3.a2.ds2',
          ),
          DosToolId.nping: DosToolStatus(
            toolId: DosToolId.nping,
            installed: true,
            version: 'Nping 0.7.95',
          ),
          DosToolId.slowhttptest: DosToolStatus(
            toolId: DosToolId.slowhttptest,
            installed: true,
            version: 'slowhttptest 1.9.0',
          ),
          DosToolId.siege: DosToolStatus(
            toolId: DosToolId.siege,
            installed: false,
          ),
          DosToolId.yersinia: DosToolStatus(
            toolId: DosToolId.yersinia,
            installed: true,
            version: 'yersinia 0.8.2',
          ),
          DosToolId.arping: DosToolStatus(
            toolId: DosToolId.arping,
            installed: true,
            version: 'arping 2.23',
          ),
          DosToolId.macof: DosToolStatus(
            toolId: DosToolId.macof,
            installed: false,
          ),
          DosToolId.mdk4: DosToolStatus(
            toolId: DosToolId.mdk4,
            installed: true,
            version: 'mdk4 4.2',
          ),
          DosToolId.aireplayNg: DosToolStatus(
            toolId: DosToolId.aireplayNg,
            installed: true,
            version: 'aireplay-ng 1.7',
          ),
        },
        interfaces: const ['eth0', 'wlan0'],
        monitorInterfaces: const ['wlan0mon'],
        activeSessionId: session?.id,
      ),
    );
  }

  @override
  Future<StartDosAttackOutput> start(StartDosAttackInput input) async {
    if (!input.confirmed) {
      return const StartDosAttackFailed(
        InvalidOperation('dos_confirmation_required'),
      );
    }
    if (_activeSession != null) {
      return const StartDosAttackFailed(
        CouldNotExecute('dos_session_already_running'),
      );
    }
    _stopTimer?.cancel();
    _stopTimer = null;
    _cancelRunTimers();

    final startedAt = DateTime.now();
    final session = DosSession(
      id: 'mock-${startedAt.microsecondsSinceEpoch}',
      techniqueId: input.config.techniqueId,
      config: input.config,
      startedAt: startedAt,
      pid: _mockPid,
    );
    _activeSession = session;

    _events.add(
      DosSessionStarted(
        sessionId: session.id,
        startedAt: startedAt,
        pid: _mockPid,
      ),
    );
    _events.add(
      DosSessionLog(
        text:
            '[simulado] Iniciando ${_techniqueLabel(session)} contra '
            '${_targetLabel(session.config)}; la ejecución es una simulación.',
        sessionId: session.id,
      ),
    );
    _logTimer = Timer.periodic(_logInterval, (_) => _onTick(session));
    _finishTimer = Timer(_autoFinishAfter, () => _complete(session));
    return StartDosAttackSuccess(session);
  }

  @override
  Future<StopDosAttackOutput> stop(StopDosAttackInput input) async {
    final session = _activeSession;
    if (session == null) {
      return const StopDosAttackFailed(
        InvalidOperation('dos_no_active_session'),
      );
    }
    final requested = input.sessionId;
    if (requested != null && requested != session.id) {
      return const StopDosAttackFailed(
        InvalidOperation('dos_no_active_session'),
      );
    }

    final finishedAt = DateTime.now();
    _cancelRunTimers();
    _activeSession = null;
    _events.add(
      DosSessionLog(
        text:
            '[simulado] Deteniendo ${_techniqueLabel(session)} contra '
            '${_targetLabel(session.config)} (SIGINT simulado).',
        sessionId: session.id,
      ),
    );
    _record(
      session,
      outcome: DosOutcome.cancelled,
      finishedAt: finishedAt,
      exitCode: null,
    );
    _stopTimer?.cancel();
    _stopTimer = Timer(_stopDelay, () {
      _stopTimer = null;
      if (_events.isClosed) return;
      _events.add(
        DosSessionFinished(
          outcome: DosOutcome.cancelled,
          finishedAt: finishedAt,
          sessionId: session.id,
        ),
      );
    });
    return const StopDosAttackSuccess(DosOutcome.cancelled, null);
  }

  @override
  Future<Result<List<DosRunRecord>>> history({int limit = 20}) async {
    final safeLimit = limit < 0 ? 0 : limit;
    return Success(List<DosRunRecord>.unmodifiable(_history.take(safeLimit)));
  }

  void _onTick(DosSession session) {
    if (_activeSession?.id != session.id) return;
    final elapsed = DateTime.now().difference(session.startedAt);
    final seconds = (elapsed.inMilliseconds / 1000).toStringAsFixed(1);
    final progress = (elapsed.inMilliseconds / _autoFinishAfter.inMilliseconds)
        .clamp(0.0, 1.0)
        .toDouble();
    final params = _safeParams(session.config);
    final detail = params.isEmpty ? '' : ' [$params]';
    _events.add(
      DosSessionLog(
        text:
            '[simulado] ${seconds}s ${_techniqueLabel(session)} → '
            '${_targetLabel(session.config)}$detail',
        progress: progress,
        sessionId: session.id,
      ),
    );
  }

  void _complete(DosSession session) {
    if (_activeSession?.id != session.id) return;
    final finishedAt = DateTime.now();
    _cancelRunTimers();
    _activeSession = null;
    _events.add(
      DosSessionLog(
        text:
            '[simulado] Prueba simulada finalizada a los 12 s '
            '(código de salida 0).',
        progress: 1,
        sessionId: session.id,
      ),
    );
    _record(
      session,
      outcome: DosOutcome.completed,
      finishedAt: finishedAt,
      exitCode: 0,
    );
    _events.add(
      DosSessionFinished(
        outcome: DosOutcome.completed,
        finishedAt: finishedAt,
        exitCode: 0,
        sessionId: session.id,
      ),
    );
  }

  void _record(
    DosSession session, {
    required DosOutcome outcome,
    required DateTime finishedAt,
    required int? exitCode,
  }) {
    final spec = _catalog.byId(session.techniqueId);
    final config = session.config;
    final record = DosRunRecord(
      id: session.id,
      startedAt: session.startedAt,
      finishedAt: finishedAt,
      techniqueId: session.techniqueId,
      family: spec?.family ?? DosFamily.transport,
      target: config.target,
      port: config.intParam('port'),
      durationSeconds: config.intParam('duration'),
      rate: config.intParam('rate'),
      concurrency: config.intParam('concurrency'),
      interfaceName: config.stringParam('interface'),
      bssid: config.stringParam('bssid'),
      spoofSource: config.stringParam('spoofSource'),
      exitCode: exitCode,
      outcome: outcome,
    );
    _history.insert(0, record);
    if (_history.length > _maxHistory) {
      _history.removeRange(_maxHistory, _history.length);
    }
  }

  void _cancelRunTimers() {
    _logTimer?.cancel();
    _logTimer = null;
    _finishTimer?.cancel();
    _finishTimer = null;
  }

  String _techniqueLabel(DosSession session) {
    return _catalog.byId(session.techniqueId)?.label ?? session.techniqueId;
  }

  String _targetLabel(DosRunConfig config) {
    final target = config.target.trim();
    return target.isEmpty ? 'objetivo local' : target;
  }

  /// Only harmless numeric/interface parameters reach the log. Payloads and
  /// spoof sources are intentionally omitted.
  String _safeParams(DosRunConfig config) {
    const keys = [
      'port',
      'duration',
      'rate',
      'concurrency',
      'interval',
      'count',
      'interface',
      'bssid',
      'path',
    ];
    final parts = <String>[];
    for (final key in keys) {
      final value = config.param(key);
      if (value == null) continue;
      final text = value.toString().trim();
      if (text.isEmpty) continue;
      parts.add('$key=$text');
    }
    return parts.join(', ');
  }
}
