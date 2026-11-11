import 'package:equatable/equatable.dart';

import 'package:dry_devil/modules/nmap/entities/nmap_command.dart';
import 'package:dry_devil/modules/nmap/entities/nmap_host.dart';
import 'package:dry_devil/modules/nmap/entities/nmap_scan_config.dart';

/// Lifecycle phase of the feature.
enum NmapPhase { configuring, running, finished }

/// How a finished run ended.
enum NmapRunOutcome { none, completed, failed, cancelled, timedOut }

/// Which pane is shown after a scan finishes.
enum NmapResultView { console, results }

/// Which discovery pane is active in the result screen.
enum NmapResultPane { list, topology }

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
    required this.elapsed,
    required this.report,
    required this.reportError,
    required this.reportLoading,
    required this.view,
    required this.resultPane,
    required this.selectedHostIndex,
    required this.hostDetailOpen,
    required this.historySaved,
    required this.historyError,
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
      truncated = false,
      elapsed = null,
      report = null,
      reportError = null,
      reportLoading = false,
      view = NmapResultView.console,
      resultPane = NmapResultPane.list,
      selectedHostIndex = 0,
      hostDetailOpen = false,
      historySaved = false,
      historyError = null;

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

  /// Live duration of the run. Updated by the cubit once per second so the
  /// compact counter does not freeze while nmap is still working.
  final Duration? elapsed;
  final NmapScanReport? report;
  final String? reportError;
  final bool reportLoading;
  final NmapResultView view;
  final NmapResultPane resultPane;

  /// Index of the host shown in the app bar and in the wide detail pane.
  final int selectedHostIndex;

  /// Whether the compact layout is showing the selected host detail.
  final bool hostDetailOpen;
  final bool historySaved;
  final String? historyError;

  bool get hasPrevious => step.index > 0;

  bool get canGoNext => step != NmapStep.confirm && command != null;

  bool get canExecute =>
      phase == NmapPhase.configuring &&
      step == NmapStep.confirm &&
      command != null &&
      privilegeKnown;

  /// Hosts that can be inspected in the report view.
  List<NmapHost> get reportHosts => report?.visibleHosts ?? const <NmapHost>[];

  /// Selected host clamped to the current report (the report can shrink after
  /// a new scan while the state keeps the previous index).
  NmapHost? get selectedHost {
    final hosts = reportHosts;
    if (hosts.isEmpty) return null;
    final safe = selectedHostIndex < 0
        ? 0
        : selectedHostIndex >= hosts.length
        ? hosts.length - 1
        : selectedHostIndex;
    return hosts[safe];
  }

  int get selectedHostNumber {
    final hosts = reportHosts;
    if (hosts.isEmpty) return 0;
    final safe = selectedHostIndex < 0
        ? 0
        : selectedHostIndex >= hosts.length
        ? hosts.length - 1
        : selectedHostIndex;
    return safe + 1;
  }

  bool get canShowResults => phase == NmapPhase.finished && report != null;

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
    Object? elapsed = _unset,
    Object? report = _unset,
    Object? reportError = _unset,
    bool? reportLoading,
    NmapResultView? view,
    NmapResultPane? resultPane,
    int? selectedHostIndex,
    bool? hostDetailOpen,
    bool? historySaved,
    Object? historyError = _unset,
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
      elapsed: identical(elapsed, _unset) ? this.elapsed : elapsed as Duration?,
      report: identical(report, _unset)
          ? this.report
          : report as NmapScanReport?,
      reportError: identical(reportError, _unset)
          ? this.reportError
          : reportError as String?,
      reportLoading: reportLoading ?? this.reportLoading,
      view: view ?? this.view,
      resultPane: resultPane ?? this.resultPane,
      selectedHostIndex: selectedHostIndex ?? this.selectedHostIndex,
      hostDetailOpen: hostDetailOpen ?? this.hostDetailOpen,
      historySaved: historySaved ?? this.historySaved,
      historyError: identical(historyError, _unset)
          ? this.historyError
          : historyError as String?,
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
    elapsed,
    report,
    reportError,
    reportLoading,
    view,
    resultPane,
    selectedHostIndex,
    hostDetailOpen,
    historySaved,
    historyError,
  ];
}
