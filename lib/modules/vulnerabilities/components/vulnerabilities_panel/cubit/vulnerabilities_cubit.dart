import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/vulnerabilities/components/vulnerabilities_panel/cubit/vulnerabilities_state.dart';
import 'package:dry_devil/modules/vulnerabilities/entities/exploit_candidate.dart';
import 'package:dry_devil/modules/vulnerabilities/entities/vuln_finding.dart';
import 'package:dry_devil/modules/vulnerabilities/entities/vuln_run_session.dart';
import 'package:dry_devil/modules/vulnerabilities/entities/vuln_scan_record.dart';
import 'package:dry_devil/modules/vulnerabilities/entities/vuln_target.dart';
import 'package:dry_devil/modules/vulnerabilities/entities/vuln_tool.dart';
import 'package:dry_devil/modules/vulnerabilities/services/exploit/i_exploit_service.dart';
import 'package:dry_devil/modules/vulnerabilities/services/exploit/input_output/discover_exploits/discover_exploits_input.dart';
import 'package:dry_devil/modules/vulnerabilities/services/exploit/input_output/discover_exploits/discover_exploits_output.dart';
import 'package:dry_devil/modules/vulnerabilities/services/exploit/input_output/run_exploit/run_exploit_input.dart';
import 'package:dry_devil/modules/vulnerabilities/services/exploit/input_output/run_exploit/run_exploit_output.dart';
import 'package:dry_devil/modules/vulnerabilities/services/vuln_history/i_vulnerability_history_service.dart';
import 'package:dry_devil/modules/vulnerabilities/services/vuln_history/input_output/save_vuln_scan/save_vuln_scan_input.dart';
import 'package:dry_devil/modules/vulnerabilities/services/vuln_history/input_output/save_vuln_scan/save_vuln_scan_output.dart';
import 'package:dry_devil/modules/vulnerabilities/services/vuln_scan/i_vuln_scan_service.dart';
import 'package:dry_devil/modules/vulnerabilities/services/vuln_scan/input_output/detect_tools/detect_tools_output.dart';
import 'package:dry_devil/modules/vulnerabilities/services/vuln_scan/input_output/parse_findings/parse_vuln_findings_input.dart';
import 'package:dry_devil/modules/vulnerabilities/services/vuln_scan/input_output/parse_findings/parse_vuln_findings_output.dart';
import 'package:dry_devil/modules/vulnerabilities/services/vuln_scan/input_output/start_scan/start_vuln_scan_input.dart';
import 'package:dry_devil/modules/vulnerabilities/services/vuln_scan/input_output/start_scan/start_vuln_scan_output.dart';

/// Coordina el asistente de vulnerabilidades: detección, hallazgos y
/// explotación autorizada.
final class VulnerabilitiesCubit extends Cubit<VulnerabilitiesState> {
  VulnerabilitiesCubit({
    required IVulnScanService vulnScanService,
    required IExploitService exploitService,
    required IVulnerabilityHistoryService historyService,
    this.detectionTimeout = const Duration(minutes: 10),
    this.openVasDetectionTimeout = const Duration(minutes: 60),
    this.exploitTimeout = const Duration(minutes: 5),
  }) : _vulnScanService = vulnScanService,
       _exploitService = exploitService,
       _historyService = historyService,
       super(const VulnerabilitiesState.initial());

  /// Máximo de líneas conservadas en memoria para la Pi Zero 2 W.
  static const int maxLogLines = 200;

  /// Máximo de caracteres del log guardado en el historial.
  static const int maxLogExcerptChars = 2000;

  /// Tope de hallazgos con descubrimiento recordado para no repetir el proceso.
  static const int maxDiscoveryCacheEntries = 16;

  /// Mensaje cuando ninguna fuente reporta cobertura para las CVEs.
  static const String noExploitsMessage =
      'No hay módulo de Metasploit ni script NSE para las CVEs de este hallazgo';

  /// Mensaje cuando hay candidatos pero ningún motor puede ejecutarlos.
  static const String noEngineAvailableMessage =
      'Hay candidatos para este hallazgo, pero ningún motor está disponible. '
      'Instalá o configurá Metasploit (msfconsole) o Nmap NSE para ejecutarlos.';

  final IVulnScanService _vulnScanService;
  final IExploitService _exploitService;
  final IVulnerabilityHistoryService _historyService;
  final Duration detectionTimeout;
  final Duration openVasDetectionTimeout;
  final Duration exploitTimeout;

  VulnRunSession? _session;
  StreamSubscription<String>? _stdoutSubscription;
  StreamSubscription<String>? _stderrSubscription;
  StreamSubscription<double>? _progressSubscription;
  Timer? _timeoutTimer;

  bool _initialized = false;
  bool _starting = false;
  bool _timedOut = false;

  /// Candidatos descubiertos por `finding.key` para reabrir sin otro msfconsole.
  final Map<String, List<ExploitCandidate>> _discoveryCache =
      <String, List<ExploitCandidate>>{};

  /// Descarta respuestas viejas si el operador abre otro hallazgo.
  int _discoveryRequest = 0;

  VulnerabilitiesStep? _runStep;
  DateTime? _startedAt;
  DateTime? _authorizationAt;

  /// Carga ambos listados de herramientas una sola vez.
  Future<void> init() async {
    if (_initialized || isClosed) return;
    _initialized = true;

    final detectionFuture = _vulnScanService.detectTools();
    final exploitFuture = _exploitService.detectTools();
    final detection = await detectionFuture;
    final exploit = await exploitFuture;
    if (isClosed) return;

    final detectionTools = switch (detection) {
      DetectToolsSuccess(:final statuses) => statuses,
      DetectToolsFailed() => const <VulnToolStatus>[],
    };
    final message = detection is DetectToolsFailed
        ? 'No se pudieron detectar las herramientas de detección.'
        : exploit.isEmpty
        ? 'No se pudieron detectar las herramientas de explotación.'
        : null;

    emit(
      state.copyWith(
        detectionTools: detectionTools,
        exploitTools: exploit,
        selectedDetectionTool:
            _firstAvailableDetection(detectionTools) ??
            state.selectedDetectionTool,
        selectedExploitTool:
            _firstAvailableExploit(exploit) ?? state.selectedExploitTool,
        message: message,
      ),
    );
  }

  void goToStep(VulnerabilitiesStep step) {
    if (_isRunning) return;
    if (state.step == step) return;
    emit(state.copyWith(step: step));
  }

  void nextStep() {
    if (!state.canGoNext) return;
    goToStep(VulnerabilitiesStep.values[state.step.index + 1]);
  }

  void previousStep() {
    if (!state.hasPrevious) return;
    goToStep(VulnerabilitiesStep.values[state.step.index - 1]);
  }

  void selectDetectionTool(VulnDetectionTool tool) {
    if (_isRunning || state.selectedDetectionTool == tool) return;
    emit(state.copyWith(selectedDetectionTool: tool, message: null));
  }

  void selectExploitTool(VulnExploitTool tool) {
    if (_isRunning) return;
    if (!state.exploitToolsWithCandidates.contains(tool)) return;
    if (state.selectedExploitTool == tool) return;
    _authorizationAt = null;
    emit(
      state.copyWith(
        selectedExploitTool: tool,
        selectedCandidate: _firstCandidateForTool(tool),
        authorizationConfirmed: false,
        message: null,
      ),
    );
  }

  /// Cambiar el objetivo invalida la autorización anterior.
  void setTarget(VulnTarget target) {
    if (_isRunning) return;
    _authorizationAt = null;
    emit(
      state.copyWith(
        target: target,
        authorizationConfirmed: false,
        message: null,
      ),
    );
  }

  /// Inicia la detección con la herramienta seleccionada.
  Future<void> startDetection() async {
    if (!state.canStartDetection || _starting || isClosed) return;
    final tool = state.selectedDetectionTool!;
    final status = _detectionStatus(tool);
    if (status != null &&
        !status.isAvailable &&
        tool != VulnDetectionTool.openVas) {
      emit(
        state.copyWith(
          phase: VulnRunPhase.failed,
          message: _toolBlockedMessage(status),
        ),
      );
      return;
    }

    _starting = true;
    _timedOut = false;
    _runStep = VulnerabilitiesStep.detection;
    _startedAt = DateTime.now();
    _authorizationAt = null;
    emit(
      state.copyWith(
        step: VulnerabilitiesStep.detection,
        phase: VulnRunPhase.running,
        message: null,
        logLines: const [],
        findings: const [],
        selectedFinding: null,
        candidates: const [],
        selectedCandidate: null,
        selectedExploitTool: null,
        discoveringExploits: false,
        authorizationConfirmed: false,
        historySaved: false,
        progress: null,
      ),
    );

    final output = await _vulnScanService.start(
      StartVulnScanInput(tool: tool, target: state.target),
    );
    if (isClosed) {
      _starting = false;
      return;
    }

    switch (output) {
      case StartVulnScanSuccess(:final session):
        _session = session;
        _startTimeout(
          tool == VulnDetectionTool.openVas
              ? openVasDetectionTimeout
              : detectionTimeout,
        );
        _attachSession(session);
      case StartVulnScanFailed(:final error):
        _session = null;
        final message = _errorMessage(
          error,
          fallback: 'No se pudo iniciar la detección.',
        );
        emit(
          state.copyWith(
            phase: VulnRunPhase.failed,
            logLines: [message],
            message: message,
          ),
        );
    }
    _starting = false;
  }

  /// Cancela la detección en curso.
  void stopDetection() => _stop();

  /// Abre un hallazgo, descubre candidatos curados y dinámicos y deja el
  /// resultado listo para el paso de ejecución.
  ///
  /// No cambia de paso: el operador avanza con `›` una vez elegido el hallazgo.
  Future<void> openFinding(VulnFinding finding) async {
    if (_isRunning) return;
    final request = ++_discoveryRequest;
    _authorizationAt = null;

    final cached = _discoveryCache[finding.key];
    final cachedCandidates = cached ?? const <ExploitCandidate>[];
    final cachedCandidate = _firstRunnableCandidate(cachedCandidates);
    emit(
      state.copyWith(
        phase: VulnRunPhase.idle,
        selectedFinding: finding,
        candidates: cachedCandidates,
        selectedCandidate: cachedCandidate,
        selectedExploitTool: cachedCandidate?.tool,
        authorizationConfirmed: false,
        discoveringExploits: cached == null,
        message: cached == null ? null : _discoveryMessage(cachedCandidates),
      ),
    );
    if (cached != null) return;

    final output = await _exploitService.discover(
      DiscoverExploitsInput(finding: finding),
    );
    if (output is DiscoverExploitsSuccess) {
      _cacheDiscovery(finding.key, output.candidates);
    }
    if (isClosed ||
        request != _discoveryRequest ||
        state.selectedFinding != finding) {
      return;
    }

    switch (output) {
      case DiscoverExploitsSuccess(:final candidates):
        final candidate = _firstRunnableCandidate(candidates);
        emit(
          state.copyWith(
            candidates: candidates,
            selectedCandidate: candidate,
            selectedExploitTool: candidate?.tool,
            discoveringExploits: false,
            message: _discoveryMessage(candidates),
          ),
        );
      case DiscoverExploitsFailed(:final error):
        emit(
          state.copyWith(
            candidates: const [],
            selectedCandidate: null,
            selectedExploitTool: null,
            discoveringExploits: false,
            message: _errorMessage(
              error,
              fallback: 'No se pudieron buscar exploits para este hallazgo.',
            ),
          ),
        );
    }
  }

  /// Mensaje tras el descubrimiento: sin candidatos o sin motor ejecutable.
  String? _discoveryMessage(List<ExploitCandidate> candidates) {
    if (candidates.isEmpty) return noExploitsMessage;
    final engines = <VulnExploitTool>{
      for (final candidate in candidates) candidate.tool,
    };
    final anyAvailable = engines.any((tool) {
      final status = _exploitStatus(tool);
      return status == null || status.isAvailable;
    });
    return anyAvailable ? null : noEngineAvailableMessage;
  }

  void _cacheDiscovery(String key, List<ExploitCandidate> candidates) {
    _discoveryCache[key] = List<ExploitCandidate>.unmodifiable(candidates);
    if (_discoveryCache.length > maxDiscoveryCacheEntries) {
      _discoveryCache.remove(_discoveryCache.keys.first);
    }
  }

  /// Cambiar el candidato exige confirmar la autorización otra vez.
  void selectCandidate(ExploitCandidate candidate) {
    if (_isRunning || state.selectedCandidate == candidate) return;
    _authorizationAt = null;
    emit(
      state.copyWith(
        selectedExploitTool: candidate.tool,
        selectedCandidate: candidate,
        authorizationConfirmed: false,
        message: null,
      ),
    );
  }

  void setAuthorizationConfirmed(bool confirmed) {
    if (_isRunning) return;
    _authorizationAt = confirmed ? (_authorizationAt ?? DateTime.now()) : null;
    emit(state.copyWith(authorizationConfirmed: confirmed, message: null));
  }

  void setLhost(String? lhost) {
    if (_isRunning) return;
    final value = lhost?.trim();
    emit(
      state.copyWith(
        lhost: (value == null || value.isEmpty) ? null : value,
        message: null,
      ),
    );
  }

  void setLport(int? lport) {
    if (_isRunning) return;
    emit(state.copyWith(lport: lport, message: null));
  }

  /// Ejecuta el candidato seleccionado; el repositorio revalida la autorización.
  Future<void> runExploit() async {
    if (!state.canRunExploit || _starting || isClosed) return;
    final candidate = state.selectedCandidate!;
    final port = state.selectedFinding?.port ?? candidate.defaultPort;
    if (port == null) {
      emit(
        state.copyWith(
          message: 'No se pudo determinar el puerto del hallazgo seleccionado.',
        ),
      );
      return;
    }

    final status = _exploitStatus(candidate.tool);
    if (status != null && !status.isAvailable) {
      emit(
        state.copyWith(
          phase: VulnRunPhase.failed,
          message: _toolBlockedMessage(status),
        ),
      );
      return;
    }

    _starting = true;
    _timedOut = false;
    _runStep = VulnerabilitiesStep.exploit;
    _startedAt = DateTime.now();
    _authorizationAt = DateTime.now();
    emit(
      state.copyWith(
        phase: VulnRunPhase.running,
        message: null,
        logLines: const [],
        historySaved: false,
      ),
    );

    final output = await _exploitService.run(
      RunExploitInput(
        candidate: candidate,
        target: state.target,
        port: port,
        authorizationConfirmed: state.authorizationConfirmed,
        lhost: state.lhost,
        lport: state.lport,
      ),
    );
    if (isClosed) {
      _starting = false;
      return;
    }

    switch (output) {
      case RunExploitSuccess(:final session):
        _session = session;
        _startTimeout(exploitTimeout);
        _attachSession(session);
      case RunExploitFailed(:final error):
        _session = null;
        final message = _errorMessage(
          error,
          fallback: 'No se pudo iniciar la explotación.',
        );
        emit(
          state.copyWith(
            phase: VulnRunPhase.failed,
            logLines: [message],
            message: message,
          ),
        );
    }
    _starting = false;
  }

  /// Cancela la explotación en curso.
  void stopExploit() => _stop();

  /// Vuelve al estado inicial conservando las herramientas detectadas.
  void reset() {
    _stopSilently();
    final detectionTools = state.detectionTools;
    final exploitTools = state.exploitTools;
    emit(
      const VulnerabilitiesState.initial().copyWith(
        detectionTools: detectionTools,
        exploitTools: exploitTools,
        selectedDetectionTool: _firstAvailableDetection(detectionTools),
        selectedExploitTool: _firstAvailableExploit(exploitTools),
      ),
    );
  }

  bool get _isRunning =>
      state.phase == VulnRunPhase.running ||
      state.phase == VulnRunPhase.finishing;

  void _attachSession(VulnRunSession session) {
    final stdoutSubscription = session.stdoutLines.listen(_append);
    final stderrSubscription = session.stderrLines.listen(_append);
    _stdoutSubscription = stdoutSubscription;
    _stderrSubscription = stderrSubscription;

    final progress = session.progress;
    if (progress != null) {
      _progressSubscription = progress.listen((value) {
        if (isClosed || state.phase != VulnRunPhase.running) return;
        emit(state.copyWith(progress: value.clamp(0.0, 1.0).toDouble()));
      });
    }

    unawaited(
      Future.wait<void>([
            stdoutSubscription.asFuture<void>(),
            stderrSubscription.asFuture<void>(),
          ])
          .then((_) => session.exitCode)
          .then((exitCode) => _finish(session, exitCode))
          .catchError((Object _) {}),
    );
  }

  void _append(String text) {
    if (isClosed || state.phase != VulnRunPhase.running) return;
    final lines = [...state.logLines, text];
    if (lines.length > maxLogLines) {
      lines.removeRange(0, lines.length - maxLogLines);
    }
    emit(state.copyWith(logLines: lines));
  }

  Future<void> _finish(VulnRunSession session, int exitCode) async {
    if (isClosed || !identical(_session, session)) return;
    final step = _runStep;
    _session = null;
    _cancelTimeout();
    _cleanupSubscriptions();
    final finishedAt = DateTime.now();

    if (step == VulnerabilitiesStep.detection) {
      emit(
        state.copyWith(
          phase: VulnRunPhase.finishing,
          message: null,
          progress: null,
        ),
      );
      final parsed = await _vulnScanService.findings(
        ParseVulnFindingsInput(session),
      );
      if (isClosed || _runStep != step) return;

      final findings = switch (parsed) {
        ParseVulnFindingsSuccess(:final findings) => findings,
        ParseVulnFindingsFailed() => const <VulnFinding>[],
      };
      final parseError = parsed is ParseVulnFindingsFailed
          ? _errorMessage(
              parsed.error,
              fallback: 'No se pudieron leer los hallazgos.',
            )
          : null;
      final runFailed = exitCode != 0;
      final failed = runFailed || parseError != null;

      emit(
        state.copyWith(
          phase: failed ? VulnRunPhase.failed : VulnRunPhase.done,
          findings: findings,
          message:
              parseError ??
              (runFailed
                  ? _runFailedMessage(exitCode)
                  : findings.isEmpty
                  ? 'La detección no encontró hallazgos.'
                  : null),
          historySaved: false,
          progress: null,
        ),
      );
      final record = _recordFor(
        outcome: failed ? VulnRunOutcome.failed : VulnRunOutcome.completed,
        finishedAt: finishedAt,
        findings: findings,
      );
      if (record != null) await _persist(record);
      return;
    }

    final failed = exitCode != 0;
    emit(
      state.copyWith(
        phase: failed ? VulnRunPhase.failed : VulnRunPhase.done,
        message: failed ? _runFailedMessage(exitCode) : null,
        historySaved: false,
        progress: null,
      ),
    );
    final record = _recordFor(
      outcome: failed ? VulnRunOutcome.failed : VulnRunOutcome.completed,
      finishedAt: finishedAt,
      findings: step == VulnerabilitiesStep.exploit
          ? _exploitFindings()
          : const [],
    );
    if (record != null) await _persist(record);
  }

  void _stop() {
    if (state.phase != VulnRunPhase.running) return;
    final session = _session;
    if (session == null) return;
    final timedOut = _timedOut;
    _session = null;
    _cancelTimeout();
    _cleanupSubscriptions();
    session.stop();

    final finishedAt = DateTime.now();
    final outcome = timedOut ? VulnRunOutcome.failed : VulnRunOutcome.cancelled;
    emit(
      state.copyWith(
        phase: timedOut ? VulnRunPhase.failed : VulnRunPhase.done,
        message: timedOut ? state.message : 'Auditoría cancelada.',
        historySaved: false,
        progress: null,
      ),
    );
    final record = _recordFor(
      outcome: outcome,
      finishedAt: finishedAt,
      findings: _runStep == VulnerabilitiesStep.exploit
          ? _exploitFindings()
          : const [],
    );
    if (record != null) unawaited(_persist(record));
  }

  void _handleTimeout() {
    if (isClosed || state.phase != VulnRunPhase.running) return;
    _timedOut = true;
    emit(
      state.copyWith(
        message: _runStep == VulnerabilitiesStep.exploit
            ? 'La explotación superó el tiempo máximo (5 min).'
            : 'La detección superó el tiempo máximo (10 min).',
      ),
    );
    _stop();
  }

  void _startTimeout(Duration duration) {
    _cancelTimeout();
    _timeoutTimer = Timer(duration, _handleTimeout);
  }

  void _cancelTimeout() {
    _timeoutTimer?.cancel();
    _timeoutTimer = null;
  }

  void _cleanupSubscriptions() {
    _stdoutSubscription?.cancel();
    _stderrSubscription?.cancel();
    _progressSubscription?.cancel();
    _stdoutSubscription = null;
    _stderrSubscription = null;
    _progressSubscription = null;
  }

  void _stopSilently() {
    _cancelTimeout();
    _session?.stop();
    _session = null;
    _cleanupSubscriptions();
    _timedOut = false;
    _startedAt = null;
    _authorizationAt = null;
    _runStep = null;
  }

  List<VulnFinding> _exploitFindings() {
    final finding = state.selectedFinding;
    return finding == null ? const [] : [finding];
  }

  VulnScanRecord? _recordFor({
    required VulnRunOutcome outcome,
    required DateTime finishedAt,
    required List<VulnFinding> findings,
  }) {
    final startedAt = _startedAt;
    final step = _runStep;
    if (startedAt == null || step == null) return null;
    final tool = step == VulnerabilitiesStep.detection
        ? state.selectedDetectionTool?.name
        : state.selectedCandidate?.tool.name;
    if (tool == null) return null;

    return VulnScanRecord(
      id: '${finishedAt.microsecondsSinceEpoch}',
      tool: tool,
      target: state.target.toNmapText(),
      startedAt: startedAt,
      finishedAt: finishedAt,
      outcome: outcome,
      findings: findings,
      logExcerpt: _logExcerpt(),
      authorizationConfirmedAt: step == VulnerabilitiesStep.exploit
          ? _authorizationAt
          : null,
    );
  }

  String? _logExcerpt() {
    if (state.logLines.isEmpty) return null;
    final text = state.logLines.join('\n');
    if (text.length <= maxLogExcerptChars) return text;
    return text.substring(text.length - maxLogExcerptChars);
  }

  Future<void> _persist(VulnScanRecord record) async {
    final output = await _historyService.save(SaveVulnScanInput(record));
    if (isClosed) return;
    switch (output) {
      case SaveVulnScanSuccess():
        emit(state.copyWith(historySaved: true));
      case SaveVulnScanFailed(:final error):
        emit(
          state.copyWith(
            historySaved: false,
            message: state.message ?? _historyMessage(error),
          ),
        );
    }
  }

  String _runFailedMessage(int exitCode) {
    for (final line in state.logLines.reversed) {
      final trimmed = line.trim();
      if (trimmed.isNotEmpty) {
        return 'La auditoría falló (código $exitCode): $trimmed';
      }
    }
    return 'La auditoría falló (código $exitCode).';
  }

  String _toolBlockedMessage(VulnToolStatus status) {
    final detail = status.detail;
    final suffix = detail == null || detail.isEmpty ? '' : ' $detail';
    return '${status.label} no se puede ejecutar '
        '(${status.state.label.toLowerCase()}).$suffix '
        'Elegí una herramienta disponible.';
  }

  String _historyMessage(AppError error) {
    if (error is CouldNotExecute && error.details != null) {
      return 'No se pudo guardar el historial: ${error.details}';
    }
    return 'No se pudo guardar la auditoría en el historial.';
  }

  String _errorMessage(AppError error, {required String fallback}) {
    final mapped = switch (error) {
      InvalidOperation(:final code) => switch (code) {
        'openvas_not_configured' =>
          'OpenVAS requiere configurar gvmd y credenciales; esta versión no '
              'lo ejecuta desde la app.',
        'exploit_not_available' =>
          'La herramienta de explotación no está disponible. '
              'Instalala o elegí otro candidato.',
        'exploit_authorization_required' =>
          'Confirmá la autorización antes de ejecutar el exploit.',
        'metasploit_not_available' =>
          'Metasploit no está disponible. Instalá msfconsole.',
        'exploit_target_invalid' => 'El objetivo o el puerto no son válidos.',
        'exploit_lhost_invalid' => 'El LHOST debe ser una IPv4 válida.',
        'exploit_lport_invalid' => 'El LPORT debe estar entre 1 y 65535.',
        _ => null,
      },
      _ => null,
    };
    if (mapped != null) return mapped;
    if (error is CouldNotExecute && error.details != null) {
      return error.details!;
    }
    return fallback;
  }

  VulnToolStatus? _detectionStatus(VulnDetectionTool tool) {
    for (final status in state.detectionTools) {
      if (status.id == tool.name) return status;
    }
    return null;
  }

  VulnToolStatus? _exploitStatus(VulnExploitTool tool) {
    for (final status in state.exploitTools) {
      if (status.id == tool.name) return status;
    }
    return null;
  }

  VulnDetectionTool? _firstAvailableDetection(List<VulnToolStatus> statuses) {
    for (final status in statuses) {
      if (!status.isAvailable) continue;
      final tool = _detectionForId(status.id);
      if (tool != null) return tool;
    }
    return null;
  }

  VulnExploitTool? _firstAvailableExploit(List<VulnToolStatus> statuses) {
    for (final status in statuses) {
      if (!status.isAvailable) continue;
      final tool = _exploitForId(status.id);
      if (tool != null) return tool;
    }
    return null;
  }

  ExploitCandidate? _firstRunnableCandidate(List<ExploitCandidate> candidates) {
    for (final candidate in candidates) {
      final status = _exploitStatus(candidate.tool);
      if (status == null || status.isAvailable) return candidate;
    }
    return null;
  }

  /// Primer candidato de [tool] cuyo motor puede ejecutarse.
  ExploitCandidate? _firstCandidateForTool(VulnExploitTool tool) {
    for (final candidate in state.candidates) {
      if (candidate.tool != tool) continue;
      final status = _exploitStatus(candidate.tool);
      if (status == null || status.isAvailable) return candidate;
    }
    return null;
  }

  VulnDetectionTool? _detectionForId(String id) {
    for (final tool in VulnDetectionTool.values) {
      if (tool.name == id) return tool;
    }
    return null;
  }

  VulnExploitTool? _exploitForId(String id) {
    for (final tool in VulnExploitTool.values) {
      if (tool.name == id) return tool;
    }
    return null;
  }

  @override
  Future<void> close() {
    _cancelTimeout();
    _session?.stop();
    _session = null;
    _cleanupSubscriptions();
    _discoveryCache.clear();
    return super.close();
  }
}
