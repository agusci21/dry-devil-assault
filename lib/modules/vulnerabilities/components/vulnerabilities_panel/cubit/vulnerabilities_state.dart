import 'package:equatable/equatable.dart';

import 'package:dry_devil/modules/vulnerabilities/entities/exploit_candidate.dart';
import 'package:dry_devil/modules/vulnerabilities/entities/vuln_finding.dart';
import 'package:dry_devil/modules/vulnerabilities/entities/vuln_target.dart';
import 'package:dry_devil/modules/vulnerabilities/entities/vuln_tool.dart';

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
      progress = null;

  final VulnerabilitiesStep step;
  final VulnRunPhase phase;
  final List<VulnToolStatus> detectionTools;
  final List<VulnToolStatus> exploitTools;
  final VulnDetectionTool? selectedDetectionTool;
  final VulnExploitTool? selectedExploitTool;
  final VulnTarget target;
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

  bool get canStartDetection =>
      !_isRunning && selectedDetectionTool != null && target.isValid;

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
  ];
}
