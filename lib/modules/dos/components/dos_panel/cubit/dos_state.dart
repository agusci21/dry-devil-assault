import 'package:equatable/equatable.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/dos/entities/dos_capabilities.dart';
import 'package:dry_devil/modules/dos/entities/dos_family.dart';
import 'package:dry_devil/modules/dos/entities/dos_risk.dart';
import 'package:dry_devil/modules/dos/entities/dos_run_config.dart';
import 'package:dry_devil/modules/dos/entities/dos_run_record.dart';
import 'package:dry_devil/modules/dos/entities/dos_session.dart';
import 'package:dry_devil/modules/dos/entities/dos_technique_spec.dart';

/// Wizard phase of the DoS panel.
enum DosPhase {
  loadingCapabilities,
  selectingFamily,
  selectingTechnique,
  configuringTarget,
  configuringParams,
  confirming,
  running,
  finished,
  failed,
}

/// One line of the live execution console.
final class DosLogLine extends Equatable {
  const DosLogLine(this.text, {this.isError = false});

  final String text;
  final bool isError;

  @override
  List<Object?> get props => [text, isError];
}

const Object _unset = Object();

/// Immutable state of [DosCubit].
final class DosState extends Equatable {
  const DosState({
    required this.phase,
    required this.capabilities,
    required this.family,
    required this.technique,
    required this.target,
    required this.params,
    required this.logs,
    required this.elapsedSeconds,
    required this.exitCode,
    required this.outcome,
    required this.error,
    required this.history,
    required this.highRiskAcknowledged,
    required this.isStarting,
    required this.isStopping,
    required this.sessionId,
    required this.pid,
  });

  const DosState.initial()
    : phase = DosPhase.loadingCapabilities,
      capabilities = null,
      family = null,
      technique = null,
      target = '',
      params = const {},
      logs = const [],
      elapsedSeconds = 0,
      exitCode = null,
      outcome = DosOutcome.none,
      error = null,
      history = const [],
      highRiskAcknowledged = false,
      isStarting = false,
      isStopping = false,
      sessionId = null,
      pid = null;

  final DosPhase phase;
  final DosCapabilities? capabilities;
  final DosFamily? family;
  final DosTechniqueSpec? technique;
  final String target;
  final Map<String, Object?> params;
  final List<DosLogLine> logs;
  final int elapsedSeconds;
  final int? exitCode;
  final DosOutcome outcome;
  final AppError? error;
  final List<DosRunRecord> history;
  final bool highRiskAcknowledged;
  final bool isStarting;
  final bool isStopping;
  final String? sessionId;
  final int? pid;

  /// Resolved configuration handed to the service.
  DosRunConfig get config => DosRunConfig(
    techniqueId: technique?.id ?? '',
    target: target,
    params: params,
  );

  bool get isHighRisk => technique?.risk == DosRisk.high;

  /// Whether the wizard can step back to the previous phase.
  bool get canGoBack => switch (phase) {
    DosPhase.selectingTechnique ||
    DosPhase.configuringTarget ||
    DosPhase.configuringParams ||
    DosPhase.confirming => true,
    _ => false,
  };

  /// Short phase label rendered as the app bar subtitle.
  String get phaseLabel => switch (phase) {
    DosPhase.loadingCapabilities => 'Comprobando capacidades…',
    DosPhase.selectingFamily => 'Familia',
    DosPhase.selectingTechnique => 'Técnica',
    DosPhase.configuringTarget => technique?.label ?? 'Objetivo',
    DosPhase.configuringParams => technique?.label ?? 'Parámetros',
    DosPhase.confirming => 'Confirmar · ${technique?.label ?? ''}',
    DosPhase.running => 'En ejecución',
    DosPhase.finished => 'Finalizada',
    DosPhase.failed => 'Error',
  };

  DosState copyWith({
    DosPhase? phase,
    Object? capabilities = _unset,
    Object? family = _unset,
    Object? technique = _unset,
    String? target,
    Map<String, Object?>? params,
    List<DosLogLine>? logs,
    int? elapsedSeconds,
    Object? exitCode = _unset,
    DosOutcome? outcome,
    Object? error = _unset,
    List<DosRunRecord>? history,
    bool? highRiskAcknowledged,
    bool? isStarting,
    bool? isStopping,
    Object? sessionId = _unset,
    Object? pid = _unset,
  }) {
    return DosState(
      phase: phase ?? this.phase,
      capabilities: identical(capabilities, _unset)
          ? this.capabilities
          : capabilities as DosCapabilities?,
      family: identical(family, _unset) ? this.family : family as DosFamily?,
      technique: identical(technique, _unset)
          ? this.technique
          : technique as DosTechniqueSpec?,
      target: target ?? this.target,
      params: params ?? this.params,
      logs: logs ?? this.logs,
      elapsedSeconds: elapsedSeconds ?? this.elapsedSeconds,
      exitCode: identical(exitCode, _unset) ? this.exitCode : exitCode as int?,
      outcome: outcome ?? this.outcome,
      error: identical(error, _unset) ? this.error : error as AppError?,
      history: history ?? this.history,
      highRiskAcknowledged: highRiskAcknowledged ?? this.highRiskAcknowledged,
      isStarting: isStarting ?? this.isStarting,
      isStopping: isStopping ?? this.isStopping,
      sessionId: identical(sessionId, _unset)
          ? this.sessionId
          : sessionId as String?,
      pid: identical(pid, _unset) ? this.pid : pid as int?,
    );
  }

  @override
  List<Object?> get props => [
    phase,
    capabilities,
    family,
    technique,
    target,
    _paramsKey(params),
    Object.hashAll(logs.map((line) => '${line.isError}:${line.text}')),
    elapsedSeconds,
    exitCode,
    outcome,
    error,
    Object.hashAll(history.map((record) => record.id)),
    highRiskAcknowledged,
    isStarting,
    isStopping,
    sessionId,
    pid,
  ];
}

String _paramsKey(Map<String, Object?> params) {
  final entries = params.entries.toList()
    ..sort((a, b) => a.key.compareTo(b.key));
  return entries.map((entry) => '${entry.key}=${entry.value}').join('|');
}
