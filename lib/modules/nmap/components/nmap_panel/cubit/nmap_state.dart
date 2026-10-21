import 'package:equatable/equatable.dart';

import 'package:dry_devil/modules/nmap/entities/nmap_command.dart';
import 'package:dry_devil/modules/nmap/entities/nmap_scan_config.dart';

/// Lifecycle phase of the feature.
enum NmapPhase { configuring, running, finished }

/// How a finished run ended.
enum NmapRunOutcome { none, completed, failed, cancelled }

/// One line of the live console output.
final class NmapConsoleLine extends Equatable {
  const NmapConsoleLine(this.text, {this.isError = false});

  final String text;
  final bool isError;

  @override
  List<Object?> get props => [text, isError];
}

const Object _unset = Object();

/// Immutable state of [NmapCubit].
final class NmapState extends Equatable {
  const NmapState({
    required this.config,
    required this.step,
    required this.isRoot,
    required this.privilegeKnown,
    required this.command,
    required this.validationError,
    required this.phase,
    required this.outcome,
    required this.lines,
    required this.exitCode,
    required this.startedAt,
    required this.finishedAt,
    required this.truncated,
  });

  const NmapState.initial()
    : config = const NmapScanConfig(),
      step = NmapStep.target,
      isRoot = false,
      privilegeKnown = false,
      command = null,
      validationError = null,
      phase = NmapPhase.configuring,
      outcome = NmapRunOutcome.none,
      lines = const [],
      exitCode = null,
      startedAt = null,
      finishedAt = null,
      truncated = false;

  final NmapScanConfig config;
  final NmapStep step;
  final bool isRoot;
  final bool privilegeKnown;
  final NmapCommand? command;
  final String? validationError;
  final NmapPhase phase;
  final NmapRunOutcome outcome;
  final List<NmapConsoleLine> lines;
  final int? exitCode;
  final DateTime? startedAt;
  final DateTime? finishedAt;
  final bool truncated;

  bool get hasPrevious => step.index > 0;

  bool get canGoNext => step != NmapStep.confirm && command != null;

  bool get canExecute =>
      phase == NmapPhase.configuring &&
      step == NmapStep.confirm &&
      command != null &&
      privilegeKnown;

  Duration? get elapsed {
    final start = startedAt;
    if (start == null) return null;
    return (finishedAt ?? DateTime.now()).difference(start);
  }

  NmapState copyWith({
    NmapScanConfig? config,
    NmapStep? step,
    bool? isRoot,
    bool? privilegeKnown,
    Object? command = _unset,
    Object? validationError = _unset,
    NmapPhase? phase,
    NmapRunOutcome? outcome,
    List<NmapConsoleLine>? lines,
    Object? exitCode = _unset,
    Object? startedAt = _unset,
    Object? finishedAt = _unset,
    bool? truncated,
  }) {
    return NmapState(
      config: config ?? this.config,
      step: step ?? this.step,
      isRoot: isRoot ?? this.isRoot,
      privilegeKnown: privilegeKnown ?? this.privilegeKnown,
      command: identical(command, _unset)
          ? this.command
          : command as NmapCommand?,
      validationError: identical(validationError, _unset)
          ? this.validationError
          : validationError as String?,
      phase: phase ?? this.phase,
      outcome: outcome ?? this.outcome,
      lines: lines ?? this.lines,
      exitCode: identical(exitCode, _unset) ? this.exitCode : exitCode as int?,
      startedAt: identical(startedAt, _unset)
          ? this.startedAt
          : startedAt as DateTime?,
      finishedAt: identical(finishedAt, _unset)
          ? this.finishedAt
          : finishedAt as DateTime?,
      truncated: truncated ?? this.truncated,
    );
  }

  @override
  List<Object?> get props => [
    config,
    step,
    isRoot,
    privilegeKnown,
    command,
    validationError,
    phase,
    outcome,
    Object.hashAll(lines.map((line) => '${line.isError}:${line.text}')),
    exitCode,
    startedAt,
    finishedAt,
    truncated,
  ];
}
