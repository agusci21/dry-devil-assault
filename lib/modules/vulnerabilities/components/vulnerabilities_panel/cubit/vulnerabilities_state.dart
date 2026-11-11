import 'package:equatable/equatable.dart';

import 'package:dry_devil/modules/vulnerabilities/entities/exploit_candidate.dart';
import 'package:dry_devil/modules/vulnerabilities/entities/vuln_detection_step.dart';
import 'package:dry_devil/modules/vulnerabilities/entities/vuln_finding.dart';
import 'package:dry_devil/modules/vulnerabilities/entities/vuln_scan_profile.dart';
import 'package:dry_devil/modules/vulnerabilities/entities/vuln_scan_seed.dart';
import 'package:dry_devil/modules/vulnerabilities/entities/vuln_target.dart';
import 'package:dry_devil/modules/vulnerabilities/entities/vuln_tool.dart';
import 'package:dry_devil/modules/vulnerabilities/entities/vuln_web_page.dart';

/// Paso activo del asistente de vulnerabilidades.
enum VulnerabilitiesStep { detection, exploit }

/// Fase de la corrida actual (detección o explotación).
enum VulnRunPhase { idle, running, finishing, done, failed }

const Object _unset = Object();

/// Estado inmutable del panel de vulnerabilidades.
final class VulnerabilitiesState extends Equatable {
  const VulnerabilitiesState({
    required this.step,
    required this.phase,
    required this.detectionTools,
    required this.exploitTools,
    required this.selectedDetectionTool,
    required this.selectedExploitTool,
    required this.target,
    required this.findings,
    required this.selectedFinding,
    required this.candidates,
    required this.selectedCandidate,
    required this.authorizationConfirmed,
    required this.logLines,
    required this.message,
    required this.historySaved,
    required this.lhost,
    required this.lport,
    this.discoveringExploits = false,
    this.progress,
    this.detectionPlan = const [
      VulnDetectionTool.naabu,
      VulnDetectionTool.webProbe,
      VulnDetectionTool.nuclei,
      VulnDetectionTool.nikto,
    ],
    this.detectionSteps = const [],
    this.activeDetectionStepIndex = 0,
    this.scanPortsText = '1-10000',
    this.webPortsText = '80,443,8000,8008,8080,8081,8082,8083,8088,8180,8181,8443,8888,9000,9090',
    this.probeHttps = false,
    this.webPages = const [],
    this.openPorts = const [],
    this.seed,
    this.profile,
    this.deepScan = false,
  });

  const VulnerabilitiesState.initial()
    : step = VulnerabilitiesStep.detection,
      phase = VulnRunPhase.idle,
      detectionTools = const [],
      exploitTools = const [],
      selectedDetectionTool = null,
      selectedExploitTool = null,
      target = VulnTarget.defaultTarget,
      findings = const [],
      selectedFinding = null,
      candidates = const [],
      selectedCandidate = null,
      authorizationConfirmed = false,
      discoveringExploits = false,
      logLines = const [],
      message = null,
      historySaved = false,
      lhost = null,
      lport = null,
      progress = null,
      detectionPlan = const [
        VulnDetectionTool.naabu,
        VulnDetectionTool.webProbe,
        VulnDetectionTool.nuclei,
        VulnDetectionTool.nikto,
      ],
      detectionSteps = const [],
      activeDetectionStepIndex = 0,
      scanPortsText = '1-10000',
      webPortsText = '80,443,8000,8008,8080,8081,8082,8083,8088,8180,8181,8443,8888,9000,9090',
      probeHttps = false,
      webPages = const [],
      openPorts = const [],
      seed = null,
      profile = null,
      deepScan = false;

  final VulnerabilitiesStep step;
  final VulnRunPhase phase;
  final List<VulnToolStatus> detectionTools;
  final List<VulnToolStatus> exploitTools;
  final VulnDetectionTool? selectedDetectionTool;
  final VulnExploitTool? selectedExploitTool;
  final VulnTarget target;

  /// Contexto de descubrimiento recibido desde Nmap, si el operador entró
  /// desde el detalle de un host descubierto.
  final VulnScanSeed? seed;

  /// Perfil que rellenó el plan; `null` cuando el operador lo editó a mano.
  final VulnScanProfile? profile;

  /// Mantiene los comandos ampliados aunque el plan se edite a mano después
  /// de elegir el perfil profundo.
  final bool deepScan;

  final List<VulnFinding> findings;
  final VulnFinding? selectedFinding;
  final List<ExploitCandidate> candidates;
  final ExploitCandidate? selectedCandidate;
  final bool authorizationConfirmed;

  /// `true` mientras se consultan Metasploit/NSE para el hallazgo abierto.
  final bool discoveringExploits;

  /// Cola del log en vivo, acotada para la Pi Zero 2 W.
  final List<String> logLines;
  final String? message;
  final bool historySaved;

  /// Reverse shell opcional para los módulos de Metasploit.
  final String? lhost;
  final int? lport;

  /// Progreso de la corrida entre 0 y 1 cuando la herramienta lo publica
  /// (OpenVAS). `null` para corridas sin progreso medible.
  final double? progress;

  /// Herramientas seleccionadas y su orden de ejecución.
  final List<VulnDetectionTool> detectionPlan;

  /// Pasos de la última corrida, con logs y resultados por herramienta.
  final List<VulnDetectionStep> detectionSteps;
  final int activeDetectionStepIndex;

  /// Puertos para Naabu/Nmap (`1-10000`, `80,443,...`).
  final String scanPortsText;

  /// Puertos para el sondeo web (`80,8080,8082,...`).
  final String webPortsText;

  /// Probar también HTTPS en el sondeo web.
  final bool probeHttps;

  /// Páginas y servicios web descubiertos en la corrida.
  final List<VulnWebPage> webPages;

  /// Puertos abiertos agregados de Naabu/Nmap.
  final List<int> openPorts;

  /// Etiqueta del perfil activo o `Personalizado` si el plan se editó a mano.
  String get profileLabel => profile?.label ?? 'Personalizado';

  /// Hallazgos agrupados por host; cada grupo ordenado por severidad.
  Map<String, List<VulnFinding>> get findingsByHost {
    final grouped = <String, List<VulnFinding>>{};
    for (final finding in findings) {
      grouped.putIfAbsent(finding.host, () => <VulnFinding>[]).add(finding);
    }
    final hosts = grouped.keys.toList()..sort();
    return {
      for (final host in hosts)
        host: (grouped[host]!
          ..sort((a, b) => a.severity.rank.compareTo(b.severity.rank))),
    };
  }

  bool get _isRunning =>
      phase == VulnRunPhase.running || phase == VulnRunPhase.finishing;

  /// Motores que tienen al menos un candidato descubierto, en el orden
  /// Metasploit y luego NSE.
  List<VulnExploitTool> get exploitToolsWithCandidates {
    final withCandidates = <VulnExploitTool>{
      for (final candidate in candidates) candidate.tool,
    };
    return <VulnExploitTool>[
      for (final tool in VulnExploitTool.values)
        if (withCandidates.contains(tool)) tool,
    ];
  }

  /// `true` si hay al menos un candidato para un motor de explotación.
  bool get hasCompatibleExploits => exploitToolsWithCandidates.isNotEmpty;

  /// Estado de disponibilidad de una herramienta del plan.
  bool isToolAvailable(VulnDetectionTool tool) {
    if (tool == VulnDetectionTool.webProbe) return true;
    for (final status in detectionTools) {
      if (status.id == tool.name) return status.isAvailable;
    }
    return false;
  }

  bool get canStartDetection =>
      !_isRunning &&
      target.isValid &&
      detectionPlan.isNotEmpty &&
      detectionPlan.any(isToolAvailable);

  bool get canRunExploit =>
      !_isRunning &&
      !discoveringExploits &&
      selectedCandidate != null &&
      authorizationConfirmed &&
      target.isValid;

  bool get hasPrevious => !_isRunning && step.index > 0;

  /// El botón `›` solo avanza al paso de ejecución cuando hay un hallazgo
  /// seleccionado y la detección no está en curso.
  bool get canGoNext =>
      !_isRunning &&
      step == VulnerabilitiesStep.detection &&
      selectedFinding != null;

  VulnDetectionStep? get activeDetectionStep {
    if (detectionSteps.isEmpty) return null;
    final index = activeDetectionStepIndex.clamp(0, detectionSteps.length - 1);
    return detectionSteps[index];
  }

  bool get detectionFinished =>
      detectionSteps.isNotEmpty &&
      !_isRunning &&
      detectionSteps.every((step) => step.status.isTerminal);

  VulnerabilitiesState copyWith({
    VulnerabilitiesStep? step,
    VulnRunPhase? phase,
    List<VulnToolStatus>? detectionTools,
    List<VulnToolStatus>? exploitTools,
    Object? selectedDetectionTool = _unset,
    Object? selectedExploitTool = _unset,
    VulnTarget? target,
    List<VulnFinding>? findings,
    Object? selectedFinding = _unset,
    List<ExploitCandidate>? candidates,
    Object? selectedCandidate = _unset,
    bool? authorizationConfirmed,
    bool? discoveringExploits,
    List<String>? logLines,
    Object? message = _unset,
    bool? historySaved,
    Object? lhost = _unset,
    Object? lport = _unset,
    Object? progress = _unset,
    List<VulnDetectionTool>? detectionPlan,
    List<VulnDetectionStep>? detectionSteps,
    int? activeDetectionStepIndex,
    String? scanPortsText,
    String? webPortsText,
    bool? probeHttps,
    List<VulnWebPage>? webPages,
    List<int>? openPorts,
    Object? seed = _unset,
    Object? profile = _unset,
    bool? deepScan,
  }) {
    return VulnerabilitiesState(
      step: step ?? this.step,
      phase: phase ?? this.phase,
      detectionTools: detectionTools ?? this.detectionTools,
      exploitTools: exploitTools ?? this.exploitTools,
      selectedDetectionTool: identical(selectedDetectionTool, _unset)
          ? this.selectedDetectionTool
          : selectedDetectionTool as VulnDetectionTool?,
      selectedExploitTool: identical(selectedExploitTool, _unset)
          ? this.selectedExploitTool
          : selectedExploitTool as VulnExploitTool?,
      target: target ?? this.target,
      findings: findings ?? this.findings,
      selectedFinding: identical(selectedFinding, _unset)
          ? this.selectedFinding
          : selectedFinding as VulnFinding?,
      candidates: candidates ?? this.candidates,
      selectedCandidate: identical(selectedCandidate, _unset)
          ? this.selectedCandidate
          : selectedCandidate as ExploitCandidate?,
      authorizationConfirmed:
          authorizationConfirmed ?? this.authorizationConfirmed,
      discoveringExploits: discoveringExploits ?? this.discoveringExploits,
      logLines: logLines ?? this.logLines,
      message: identical(message, _unset) ? this.message : message as String?,
      historySaved: historySaved ?? this.historySaved,
      lhost: identical(lhost, _unset) ? this.lhost : lhost as String?,
      lport: identical(lport, _unset) ? this.lport : lport as int?,
      progress: identical(progress, _unset)
          ? this.progress
          : progress as double?,
      detectionPlan: detectionPlan ?? this.detectionPlan,
      detectionSteps: detectionSteps ?? this.detectionSteps,
      activeDetectionStepIndex:
          activeDetectionStepIndex ?? this.activeDetectionStepIndex,
      scanPortsText: scanPortsText ?? this.scanPortsText,
      webPortsText: webPortsText ?? this.webPortsText,
      probeHttps: probeHttps ?? this.probeHttps,
      webPages: webPages ?? this.webPages,
      openPorts: openPorts ?? this.openPorts,
      seed: identical(seed, _unset) ? this.seed : seed as VulnScanSeed?,
      profile: identical(profile, _unset)
          ? this.profile
          : profile as VulnScanProfile?,
      deepScan: deepScan ?? this.deepScan,
    );
  }

  @override
  List<Object?> get props => [
    step,
    phase,
    detectionTools,
    exploitTools,
    selectedDetectionTool,
    selectedExploitTool,
    target,
    findings,
    selectedFinding,
    candidates,
    selectedCandidate,
    authorizationConfirmed,
    discoveringExploits,
    logLines,
    message,
    historySaved,
    lhost,
    lport,
    progress,
    detectionPlan,
    detectionSteps,
    activeDetectionStepIndex,
    scanPortsText,
    webPortsText,
    probeHttps,
    webPages,
    openPorts,
    seed,
    profile,
    deepScan,
  ];
}
