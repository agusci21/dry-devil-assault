import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/vulnerabilities/components/vulnerabilities_panel/cubit/vulnerabilities_state.dart';
import 'package:dry_devil/modules/vulnerabilities/entities/exploit_candidate.dart';
import 'package:dry_devil/modules/vulnerabilities/entities/vuln_detection_step.dart';
import 'package:dry_devil/modules/vulnerabilities/entities/vuln_finding.dart';
import 'package:dry_devil/modules/vulnerabilities/entities/vuln_run_session.dart';
import 'package:dry_devil/modules/vulnerabilities/entities/vuln_scan_context.dart';
import 'package:dry_devil/modules/vulnerabilities/entities/vuln_scan_profile.dart';
import 'package:dry_devil/modules/vulnerabilities/entities/vuln_scan_record.dart';
import 'package:dry_devil/modules/vulnerabilities/entities/vuln_scan_seed.dart';
import 'package:dry_devil/modules/vulnerabilities/entities/vuln_scan_result.dart';
import 'package:dry_devil/modules/vulnerabilities/entities/vuln_step_control.dart';
import 'package:dry_devil/modules/vulnerabilities/entities/vuln_step_execution.dart';
import 'package:dry_devil/modules/vulnerabilities/entities/vuln_target.dart';
import 'package:dry_devil/modules/vulnerabilities/entities/vuln_tool.dart';
import 'package:dry_devil/modules/vulnerabilities/entities/vuln_web_page.dart';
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

/// Coordina el asistente de vulnerabilidades: plan de detección, hallazgos y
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

  VulnStepControl? _detectionControl;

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
    final plan = _normalizedPlan(state.detectionPlan, detectionTools);

    emit(
      state.copyWith(
        detectionTools: detectionTools,
        exploitTools: exploit,
        detectionPlan: List<VulnDetectionTool>.unmodifiable(plan),
        selectedDetectionTool:
            _firstAvailableInPlan(plan, detectionTools) ??
            (plan.isEmpty ? null : plan.first),
        selectedExploitTool:
            _firstAvailableExploit(exploit) ?? state.selectedExploitTool,
        message: message,
      ),
    );
  }

  /// Precarga el panel con un host descubierto por Nmap.
  ///
  /// Deja el perfil profundo seleccionado y conserva los hallazgos NSE que
  /// Nmap ya había interpretado. No inicia nada: el operador debe revisar y
  /// pulsar «Escanear plan».
  Future<void> applySeed(VulnScanSeed seed) async {
    if (isClosed) return;
    await init();
    if (isClosed) return;
    final target = seed.target;
    if (target == null) return;

    const profile = VulnScanProfile.deep;
    final intended = _intendedPlan(profile, seed: seed);
    final available = _availablePlan(intended, state.detectionTools);
    final selected =
        _firstAvailableInPlan(available, state.detectionTools) ??
        (available.isEmpty ? null : available.first);

    emit(
      state.copyWith(
        step: VulnerabilitiesStep.detection,
        phase: VulnRunPhase.idle,
        target: target,
        seed: seed,
        profile: profile,
        deepScan: true,
        detectionPlan: List<VulnDetectionTool>.unmodifiable(available),
        selectedDetectionTool: selected,
        scanPortsText: seed.hasOpenPorts
            ? seed.scanPortsText
            : state.scanPortsText,
        webPortsText: seed.hasWebPorts ? seed.webPortsText : state.webPortsText,
        probeHttps: seed.probeHttps,
        findings: seed.findings,
        selectedFinding: null,
        candidates: const [],
        selectedCandidate: null,
        selectedExploitTool: null,
        authorizationConfirmed: false,
        discoveringExploits: false,
        logLines: const [],
        historySaved: false,
        progress: null,
        detectionSteps: const [],
        activeDetectionStepIndex: 0,
        webPages: const [],
        openPorts: seed.openTcpPorts,
        message: _planMessage(intended, available, seed: seed),
      ),
    );
  }

  /// Aplica un perfil preestablecido al plan, conservando el contexto del host.
  void applyProfile(VulnScanProfile profile) {
    if (_isRunning) return;
    final intended = _intendedPlan(profile, seed: state.seed);
    final available = _availablePlan(intended, state.detectionTools);
    final selected =
        _firstAvailableInPlan(available, state.detectionTools) ??
        (available.isEmpty ? null : available.first);
    emit(
      state.copyWith(
        profile: profile,
        deepScan: profile == VulnScanProfile.deep,
        detectionPlan: List<VulnDetectionTool>.unmodifiable(available),
        selectedDetectionTool: selected,
        message: _planMessage(intended, available, seed: state.seed),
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
    if (_isRunning) return;
    if (!state.detectionPlan.contains(tool)) {
      toggleDetectionTool(tool);
      return;
    }
    if (state.selectedDetectionTool == tool) return;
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

  /// Añade o quita una herramienta del plan de detección.
  void toggleDetectionTool(VulnDetectionTool tool) {
    if (_isRunning) return;
    final plan = List<VulnDetectionTool>.of(state.detectionPlan);
    if (plan.contains(tool)) {
      plan.remove(tool);
    } else {
      plan.add(tool);
    }
    _emitPlan(plan);
  }

  /// Mueve una herramienta del plan hacia arriba o abajo.
  void moveDetectionTool(VulnDetectionTool tool, int delta) {
    if (_isRunning) return;
    final plan = List<VulnDetectionTool>.of(state.detectionPlan);
    final index = plan.indexOf(tool);
    if (index < 0) return;
    final target = (index + delta).clamp(0, plan.length - 1);
    if (target == index) return;
    final item = plan.removeAt(index);
    plan.insert(target, item);
    _emitPlan(plan);
  }

  void resetDetectionPlan() {
    if (_isRunning) return;
    _emitPlan(_recommendedPlan(state.detectionTools));
  }

  void _emitPlan(List<VulnDetectionTool> plan) {
    final unique = <VulnDetectionTool>[];
    for (final tool in plan) {
      if (!unique.contains(tool)) unique.add(tool);
    }
    final selected =
        _firstAvailableInPlan(unique, state.detectionTools) ??
        (unique.isEmpty ? null : unique.first);
    emit(
      state.copyWith(
        detectionPlan: List<VulnDetectionTool>.unmodifiable(unique),
        selectedDetectionTool: selected,
        profile: null,
        message: null,
      ),
    );
  }

  void setScanPorts(String value) {
    if (_isRunning) return;
    emit(state.copyWith(scanPortsText: value, message: null));
  }

  void setWebPorts(String value) {
    if (_isRunning) return;
    emit(state.copyWith(webPortsText: value, message: null));
  }

  void setProbeHttps(bool value) {
    if (_isRunning) return;
    emit(state.copyWith(probeHttps: value, message: null));
  }

  /// Cambiar el objetivo invalida la autorización y los resultados anteriores.
  void setTarget(VulnTarget target) {
    if (_isRunning) return;
    _authorizationAt = null;
    emit(
      state.copyWith(
        target: target,
        phase: VulnRunPhase.idle,
        seed: null,
        profile: null,
        deepScan: false,
        authorizationConfirmed: false,
        findings: const [],
        selectedFinding: null,
        candidates: const [],
        selectedCandidate: null,
        selectedExploitTool: null,
        detectionSteps: const [],
        activeDetectionStepIndex: 0,
        webPages: const [],
        openPorts: const [],
        progress: null,
        historySaved: false,
        message: null,
      ),
    );
  }

  /// Inicia el plan de detección configurado.
  Future<void> startDetection() async {
    if (!state.canStartDetection || _starting || isClosed) return;

    final scanText = state.scanPortsText.trim();
    final webText = state.webPortsText.trim();
    final scanPorts = scanText.isEmpty
        ? const <int>[]
        : parsePortList(scanText);
    final webPorts = webText.isEmpty
        ? const <int>[]
        : parsePortList(webText, maxPorts: 512);
    if (scanText.isNotEmpty && scanPorts.isEmpty) {
      emit(
        state.copyWith(
          message:
              'Puertos de escaneo inválidos. Usá formato 80,443,8000-8100.',
        ),
      );
      return;
    }
    if (webText.isNotEmpty && webPorts.isEmpty) {
      emit(
        state.copyWith(
          message: 'Puertos web inválidos. Usá formato 80,8080,8082.',
        ),
      );
      return;
    }

    final plan = _normalizedPlan(state.detectionPlan, state.detectionTools);
    if (plan.isEmpty) {
      emit(state.copyWith(message: 'Elegí al menos una herramienta.'));
      return;
    }

    _starting = true;
    _timedOut = false;
    _runStep = null;
    _startedAt = DateTime.now();
    _authorizationAt = null;

    var steps = <VulnDetectionStep>[
      for (final tool in plan) VulnDetectionStep(tool: tool),
    ];
    // El seed conserva los puertos y hallazgos que Nmap ya conocía: así el
    // sondeo web arranca con datos reales y los NSE no se pierden al iniciar.
    final seed = state.seed;
    var aggregate = VulnScanResult(
      findings: seed?.findings ?? const [],
      openPorts: seed?.openTcpPorts ?? const [],
    );
    var cancelled = false;
    var failedSteps = 0;

    emit(
      state.copyWith(
        step: VulnerabilitiesStep.detection,
        phase: VulnRunPhase.running,
        message: null,
        logLines: const [],
        findings: aggregate.findings,
        selectedFinding: null,
        candidates: const [],
        selectedCandidate: null,
        selectedExploitTool: null,
        discoveringExploits: false,
        authorizationConfirmed: false,
        historySaved: false,
        progress: 0,
        detectionSteps: List<VulnDetectionStep>.unmodifiable(steps),
        activeDetectionStepIndex: 0,
        webPages: const [],
        openPorts: aggregate.openPorts,
      ),
    );

    for (var index = 0; index < plan.length; index++) {
      if (isClosed) return;
      final tool = plan[index];

      if (!state.isToolAvailable(tool)) {
        var step = steps[index].copyWith(
          status: VulnStepStatus.notInstalled,
          summary: 'No instalada. ${tool.installHint}',
          finishedAt: DateTime.now(),
        );
        step = _withDetectionLog(
          step,
          'No instalada. ${tool.installHint}'.trim(),
        );
        steps = _replaceDetectionStep(steps, index, step);
        emit(
          state.copyWith(
            detectionSteps: List<VulnDetectionStep>.unmodifiable(steps),
            activeDetectionStepIndex: index,
          ),
        );
        continue;
      }

      steps = _replaceDetectionStep(
        steps,
        index,
        steps[index].copyWith(
          status: VulnStepStatus.running,
          startedAt: DateTime.now(),
        ),
      );
      emit(
        state.copyWith(
          detectionSteps: List<VulnDetectionStep>.unmodifiable(steps),
          activeDetectionStepIndex: index,
          progress: index / plan.length,
        ),
      );

      final control = VulnStepControl();
      _detectionControl = control;
      final context = VulnScanContext(
        scanPortsText: scanText,
        webPortsText: webText,
        scanPorts: scanPorts,
        webPorts: webPorts,
        openPorts: aggregate.openPorts,
        webUrls: aggregate.webPages
            .map((page) => page.url)
            .toList(growable: false),
        probeHttps: state.probeHttps,
        deepScan: state.deepScan,
      );

      VulnStepExecution execution;
      try {
        execution = await _vulnScanService.runStep(
          tool: tool,
          target: state.target,
          context: context,
          control: control,
          onLog: (line) => _appendDetectionLog(index, line),
          onProgress: (fraction) {
            if (fraction == null || isClosed) return;
            final overall = (index + fraction.clamp(0.0, 1.0)) / plan.length;
            emit(state.copyWith(progress: overall));
          },
        );
      } on Object catch (error) {
        execution = VulnStepExecution(
          error: 'Error inesperado en ${tool.label}: $error',
        );
      }
      if (isClosed) return;
      _detectionControl = null;

      aggregate = aggregate.merge(execution.result);
      final status = execution.cancelled
          ? VulnStepStatus.skipped
          : execution.error != null && execution.result.isEmpty
          ? VulnStepStatus.failed
          : VulnStepStatus.completed;
      if (status == VulnStepStatus.failed) failedSteps++;
      var step = steps[index].copyWith(
        status: status,
        result: execution.result,
        summary: execution.summary ?? execution.error,
        finishedAt: DateTime.now(),
      );
      if (execution.error != null) {
        step = _withDetectionLog(
          step,
          'Error: ${execution.error}',
          isError: true,
        );
      }
      steps = _replaceDetectionStep(steps, index, step);
      emit(
        state.copyWith(
          detectionSteps: List<VulnDetectionStep>.unmodifiable(steps),
          findings: aggregate.findings,
          webPages: aggregate.webPages,
          openPorts: aggregate.openPorts,
          activeDetectionStepIndex: index,
          progress: (index + 1) / plan.length,
        ),
      );

      if (execution.cancelled) {
        cancelled = true;
        break;
      }
    }

    if (isClosed) return;
    _starting = false;
    _detectionControl = null;
    final failed = !cancelled && failedSteps == plan.length;
    final phase = failed ? VulnRunPhase.failed : VulnRunPhase.done;
    final message = cancelled
        ? 'Auditoría cancelada.'
        : aggregate.findings.isEmpty && aggregate.webPages.isEmpty
        ? 'La detección no encontró hallazgos.'
        : null;
    emit(
      state.copyWith(
        phase: phase,
        message: message,
        progress: 1,
        historySaved: false,
        detectionSteps: List<VulnDetectionStep>.unmodifiable(steps),
        activeDetectionStepIndex: _lastStepIndex(steps),
      ),
    );
    final record = _recordFor(
      outcome: cancelled
          ? VulnRunOutcome.cancelled
          : failed
          ? VulnRunOutcome.failed
          : VulnRunOutcome.completed,
      finishedAt: DateTime.now(),
      findings: aggregate.findings,
      webPages: aggregate.webPages,
    );
    if (record != null) await _persist(record);
  }

  /// Selecciona un paso del plan para ver sus logs.
  void selectDetectionStep(int index) {
    if (index < 0 || index >= state.detectionSteps.length) return;
    emit(state.copyWith(activeDetectionStepIndex: index));
  }

  /// Cancela el paso de detección en curso.
  void stopDetection() {
    _detectionControl?.cancel();
    if (state.phase == VulnRunPhase.running) {
      emit(state.copyWith(message: 'Cancelando…'));
    }
  }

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

  /// Vuelve al estado inicial conservando herramientas y plan configurado.
  void reset() {
    _detectionControl?.cancel();
    _detectionControl = null;
    _stopSilently();
    final detectionTools = state.detectionTools;
    final exploitTools = state.exploitTools;
    final plan = state.detectionPlan;
    final scanPortsText = state.scanPortsText;
    final webPortsText = state.webPortsText;
    final probeHttps = state.probeHttps;
    emit(
      const VulnerabilitiesState.initial().copyWith(
        detectionTools: detectionTools,
        exploitTools: exploitTools,
        detectionPlan: plan,
        scanPortsText: scanPortsText,
        webPortsText: webPortsText,
        probeHttps: probeHttps,
        selectedDetectionTool:
            _firstAvailableInPlan(plan, detectionTools) ??
            (plan.isEmpty ? null : plan.first),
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
    _session = null;
    _cancelTimeout();
    _cleanupSubscriptions();
    final finishedAt = DateTime.now();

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
      findings: _exploitFindings(),
      webPages: const [],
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
      findings: _exploitFindings(),
      webPages: const [],
    );
    if (record != null) unawaited(_persist(record));
  }

  void _handleTimeout() {
    if (isClosed || state.phase != VulnRunPhase.running) return;
    _timedOut = true;
    emit(
      state.copyWith(
        message: 'La explotación superó el tiempo máximo (5 min).',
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
    required List<VulnWebPage> webPages,
  }) {
    final startedAt = _startedAt;
    final step = _runStep;
    final isExploit = step == VulnerabilitiesStep.exploit;
    if (!isExploit && startedAt == null) return null;
    if (isExploit && startedAt == null) return null;
    final tool = isExploit
        ? state.selectedCandidate?.tool.name
        : state.detectionPlan.map((tool) => tool.name).join('+');
    if (tool == null || tool.isEmpty) return null;

    return VulnScanRecord(
      id: '${finishedAt.microsecondsSinceEpoch}',
      tool: tool,
      target: state.target.toNmapText(),
      startedAt: startedAt!,
      finishedAt: finishedAt,
      outcome: outcome,
      findings: findings,
      webPages: webPages,
      logExcerpt: _logExcerpt(),
      authorizationConfirmedAt: isExploit ? _authorizationAt : null,
    );
  }

  String? _logExcerpt() {
    final lines = state.logLines.isNotEmpty
        ? state.logLines
        : [for (final step in state.detectionSteps) ...step.logs];
    if (lines.isEmpty) return null;
    final text = lines.join('\n');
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

  void _appendDetectionLog(int index, String line) {
    if (isClosed) return;
    final steps = state.detectionSteps;
    if (index < 0 || index >= steps.length) return;
    final step = _withDetectionLog(steps[index], line);
    final next = _replaceDetectionStep(steps, index, step);
    emit(
      state.copyWith(
        detectionSteps: List<VulnDetectionStep>.unmodifiable(next),
      ),
    );
  }

  VulnDetectionStep _withDetectionLog(
    VulnDetectionStep step,
    String line, {
    bool isError = false,
  }) {
    final text = isError ? 'ERROR: $line' : line;
    final logs = [...step.logs, text];
    if (logs.length <= maxLogLines) {
      return step.copyWith(logs: List<String>.unmodifiable(logs));
    }
    return step.copyWith(
      logs: List<String>.unmodifiable(logs.sublist(logs.length - maxLogLines)),
      truncated: true,
    );
  }

  List<VulnDetectionStep> _replaceDetectionStep(
    List<VulnDetectionStep> steps,
    int index,
    VulnDetectionStep step,
  ) {
    final next = [...steps];
    next[index] = step;
    return next;
  }

  int _lastStepIndex(List<VulnDetectionStep> steps) {
    for (var index = steps.length - 1; index >= 0; index--) {
      if (steps[index].status != VulnStepStatus.pending) return index;
    }
    return 0;
  }

  List<VulnDetectionTool> _normalizedPlan(
    List<VulnDetectionTool> plan,
    List<VulnToolStatus> statuses,
  ) {
    final unique = <VulnDetectionTool>[];
    for (final tool in plan) {
      if (!unique.contains(tool)) unique.add(tool);
    }
    return unique;
  }

  /// Plan propuesto por un perfil, antes de filtrar herramientas ausentes.
  List<VulnDetectionTool> _intendedPlan(
    VulnScanProfile profile, {
    VulnScanSeed? seed,
  }) {
    final hasSeed = seed != null;
    final hasPorts = seed?.hasOpenPorts ?? false;
    final hasWeb = seed?.hasWebPorts ?? false;

    return switch (profile) {
      VulnScanProfile.quick => <VulnDetectionTool>[
        if (!hasSeed || !hasPorts) VulnDetectionTool.naabu,
        if (!hasSeed || hasWeb) VulnDetectionTool.nuclei,
        VulnDetectionTool.nmapVuln,
      ],
      VulnScanProfile.web => const <VulnDetectionTool>[
        VulnDetectionTool.webProbe,
        VulnDetectionTool.nuclei,
        VulnDetectionTool.nikto,
        VulnDetectionTool.wapiti,
      ],
      VulnScanProfile.deep =>
        hasSeed && hasPorts && !hasWeb
            ? const <VulnDetectionTool>[VulnDetectionTool.nmapVuln]
            : <VulnDetectionTool>[
                if (!hasSeed || !hasPorts) VulnDetectionTool.naabu,
                VulnDetectionTool.webProbe,
                VulnDetectionTool.nuclei,
                VulnDetectionTool.nikto,
                VulnDetectionTool.wapiti,
                VulnDetectionTool.nmapVuln,
              ],
      VulnScanProfile.openVas => const <VulnDetectionTool>[
        VulnDetectionTool.openVas,
      ],
    };
  }

  /// Quita del plan las herramientas que no están instaladas.
  List<VulnDetectionTool> _availablePlan(
    List<VulnDetectionTool> intended,
    List<VulnToolStatus> statuses,
  ) {
    final available = <String>{
      for (final status in statuses)
        if (status.isAvailable) status.id,
    };
    final unique = <VulnDetectionTool>[];
    for (final tool in intended) {
      if (unique.contains(tool)) continue;
      if (tool == VulnDetectionTool.webProbe || available.contains(tool.name)) {
        unique.add(tool);
      }
    }
    return unique;
  }

  String? _planMessage(
    List<VulnDetectionTool> intended,
    List<VulnDetectionTool> available, {
    VulnScanSeed? seed,
  }) {
    final missing = <String>[
      for (final tool in intended)
        if (!available.contains(tool)) tool.label,
    ];
    if (missing.isNotEmpty) {
      return 'Se omitieron herramientas no disponibles: ${missing.join(', ')}. '
          'Revisá Inicio → Software o la configuración de OpenVAS.';
    }
    if (seed != null &&
        seed.hasOpenPorts &&
        !seed.hasWebPorts &&
        intended.length == 1 &&
        intended.first == VulnDetectionTool.nmapVuln) {
      return 'Nmap no reportó servicios web; se omite el escaneo web.';
    }
    return null;
  }

  List<VulnDetectionTool> _recommendedPlan(List<VulnToolStatus> statuses) {
    final available = <String>{
      for (final status in statuses)
        if (status.isAvailable) status.id,
    };
    final plan = <VulnDetectionTool>[
      for (final tool in VulnDetectionTool.values)
        if (tool.recommendedByDefault &&
            (tool == VulnDetectionTool.webProbe ||
                available.contains(tool.name)))
          tool,
    ];
    if (!plan.contains(VulnDetectionTool.webProbe)) {
      plan.insert(0, VulnDetectionTool.webProbe);
    }
    return plan;
  }

  VulnDetectionTool? _firstAvailableInPlan(
    List<VulnDetectionTool> plan,
    List<VulnToolStatus> statuses,
  ) {
    final available = <String>{
      for (final status in statuses)
        if (status.isAvailable) status.id,
    };
    for (final tool in plan) {
      if (tool == VulnDetectionTool.webProbe || available.contains(tool.name)) {
        return tool;
      }
    }
    return null;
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

  VulnToolStatus? _exploitStatus(VulnExploitTool tool) {
    for (final status in state.exploitTools) {
      if (status.id == tool.name) return status;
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

  VulnExploitTool? _exploitForId(String id) {
    for (final tool in VulnExploitTool.values) {
      if (tool.name == id) return tool;
    }
    return null;
  }

  @override
  Future<void> close() {
    _cancelTimeout();
    _detectionControl?.cancel();
    _detectionControl = null;
    _session?.stop();
    _session = null;
    _cleanupSubscriptions();
    _discoveryCache.clear();
    return super.close();
  }
}
