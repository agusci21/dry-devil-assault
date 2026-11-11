import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/formatters/format.dart';
import 'package:dry_devil/modules/home/services/system_info/i_system_info_service.dart';
import 'package:dry_devil/modules/home/services/system_info/input_output/get_system_info/get_system_info_input.dart';
import 'package:dry_devil/modules/home/services/system_info/input_output/get_system_info/get_system_info_output.dart';
import 'package:dry_devil/modules/nmap/components/nmap_panel/cubit/nmap_state.dart';
import 'package:dry_devil/modules/nmap/entities/nmap_inactivity_watchdog.dart';
import 'package:dry_devil/modules/nmap/entities/nmap_scan_config.dart';
import 'package:dry_devil/modules/nmap/entities/nmap_host.dart';
import 'package:dry_devil/modules/nmap/entities/nmap_ip_target.dart';
import 'package:dry_devil/modules/nmap/entities/nmap_scan_record.dart';
import 'package:dry_devil/modules/nmap/entities/nmap_session.dart';
import 'package:dry_devil/modules/nmap/services/command_builder/i_nmap_command_builder.dart';
import 'package:dry_devil/modules/nmap/services/command_builder/input_output/build_nmap_command_input.dart';
import 'package:dry_devil/modules/nmap/services/command_builder/input_output/build_nmap_command_output.dart';
import 'package:dry_devil/modules/nmap/services/nmap/i_nmap_service.dart';
import 'package:dry_devil/modules/nmap/services/nmap/input_output/check_nmap_privilege/check_nmap_privilege_input.dart';
import 'package:dry_devil/modules/nmap/services/nmap/input_output/check_nmap_privilege/check_nmap_privilege_output.dart';
import 'package:dry_devil/modules/nmap/services/nmap/input_output/start_nmap_scan/start_nmap_scan_input.dart';
import 'package:dry_devil/modules/nmap/services/nmap/input_output/start_nmap_scan/start_nmap_scan_output.dart';
import 'package:dry_devil/modules/nmap/services/nmap_history/i_nmap_history_service.dart';
import 'package:dry_devil/modules/nmap/services/nmap_history/input_output/save_nmap_scan/save_nmap_scan_input.dart';
import 'package:dry_devil/modules/nmap/services/nmap_history/input_output/save_nmap_scan/save_nmap_scan_output.dart';
import 'package:dry_devil/modules/nmap/services/report_parser/i_nmap_report_parser.dart';
import 'package:dry_devil/modules/nmap/services/report_parser/input_output/parse_nmap_report_input.dart';
import 'package:dry_devil/modules/nmap/services/report_parser/input_output/parse_nmap_report_output.dart';

/// Coordinates the Nmap wizard, command preview, live console and discoveries.
final class NmapCubit extends Cubit<NmapState> {
  NmapCubit({
    required INmapService service,
    required INmapCommandBuilder builder,
    required INmapReportParser reportParser,
    required INmapHistoryService historyService,
    ISystemInfoService? systemInfoService,
    this.elapsedTick = const Duration(seconds: 1),
  }) : _service = service,
       _builder = builder,
       _reportParser = reportParser,
       _historyService = historyService,
       _systemInfoService = systemInfoService,
       super(const NmapState.initial());

  /// Keeps the output bounded on the 512 MB target.
  static const int maxOutputLines = 2000;

  final INmapService _service;
  final INmapCommandBuilder _builder;
  final INmapReportParser _reportParser;
  final INmapHistoryService _historyService;
  final ISystemInfoService? _systemInfoService;

  /// How often the elapsed counter is refreshed while nmap is running.
  final Duration elapsedTick;

  NmapSession? _session;
  StreamSubscription<String>? _stdoutSubscription;
  StreamSubscription<String>? _stderrSubscription;
  Timer? _elapsedTimer;
  NmapInactivityWatchdog? _watchdog;
  bool _initialized = false;
  bool _starting = false;
  bool _cancelled = false;
  bool _stalled = false;

  /// Once the operator edits the target, the local subnet suggestion must not
  /// overwrite it when the system snapshot arrives.
  bool _targetTouched = false;

  /// Checks privileges once and builds the first preview.
  Future<void> initialize() async {
    if (_initialized) return;
    _initialized = true;
    final output = await _service.checkPrivilege(
      const CheckNmapPrivilegeInput(),
    );
    if (isClosed) return;
    final isRoot = switch (output) {
      CheckNmapPrivilegeSuccess(:final isRoot) => isRoot,
      CheckNmapPrivilegeFailed() => false,
    };
    emit(_rebuild(state.copyWith(isRoot: isRoot, privilegeKnown: true)));
    await _refreshLocalTarget();
  }

  /// Applies a new configuration and rebuilds the preview.
  void updateConfig(NmapScanConfig config) {
    if (state.phase != NmapPhase.configuring) return;
    if (config.targets != state.config.targets) _targetTouched = true;
    emit(_rebuild(state.copyWith(config: config)));
  }

  void goToStep(NmapStep step) {
    if (state.phase != NmapPhase.configuring) return;
    emit(state.copyWith(step: step));
  }

  void nextStep() {
    if (!state.canGoNext) return;
    goToStep(NmapStep.values[state.step.index + 1]);
  }

  void previousStep() {
    if (!state.hasPrevious || state.phase != NmapPhase.configuring) return;
    goToStep(NmapStep.values[state.step.index - 1]);
  }

  /// Starts the previewed command and streams its output into the state.
  Future<void> start() async {
    final command = state.command;
    if (!state.canExecute || command == null || _starting) return;
    _starting = true;
    _cancelled = false;
    _stalled = false;
    _cancelWatchdog();

    final output = await _service.start(
      StartNmapScanInput(
        command,
        inactivityTimeout: state.config.inactivityTimeout,
      ),
    );
    if (isClosed) {
      _starting = false;
      return;
    }

    switch (output) {
      case StartNmapScanSuccess(:final session):
        _session = session;
        emit(
          state.copyWith(
            phase: NmapPhase.running,
            outcome: NmapRunOutcome.none,
            lines: const [],
            exitCode: null,
            startedAt: DateTime.now(),
            finishedAt: null,
            truncated: false,
            elapsed: Duration.zero,
            report: null,
            reportError: null,
            reportLoading: false,
            view: NmapResultView.console,
            resultPane: NmapResultPane.list,
            selectedHostIndex: 0,
            hostDetailOpen: false,
            historySaved: false,
            historyError: null,
          ),
        );
        _watchdog = NmapInactivityWatchdog(
          timeout: state.config.inactivityTimeout,
          onStall: _onStall,
        )..arm();
        _startElapsedTimer();
        final stdoutSubscription = session.stdoutLines.listen((line) {
          _watchdog?.touch();
          _append(line, isError: false);
        });
        final stderrSubscription = session.stderrLines.listen((line) {
          _watchdog?.touch();
          _append(line, isError: true);
        });
        _stdoutSubscription = stdoutSubscription;
        _stderrSubscription = stderrSubscription;
        unawaited(
          Future.wait<void>([
            stdoutSubscription.asFuture<void>(),
            stderrSubscription.asFuture<void>(),
          ]).then((_) => session.exitCode).then(_finish),
        );
      case StartNmapScanFailed(:final error):
        emit(
          state.copyWith(
            phase: NmapPhase.finished,
            outcome: NmapRunOutcome.failed,
            lines: [NmapConsoleLine(_message(error), isError: true)],
            finishedAt: DateTime.now(),
            elapsed: Duration.zero,
            reportLoading: false,
          ),
        );
    }
    _starting = false;
  }

  /// Stops the running process, if any.
  void stop() {
    if (state.phase != NmapPhase.running) return;
    _cancelled = true;
    _cancelWatchdog();
    _session?.stop();
    _session = null;
    _cancelElapsedTimer();
    _cleanupSubscriptions();
    final finishedAt = DateTime.now();
    final elapsed = _elapsedUntil(finishedAt) ?? Duration.zero;
    emit(
      state.copyWith(
        phase: NmapPhase.finished,
        outcome: NmapRunOutcome.cancelled,
        finishedAt: finishedAt,
        elapsed: elapsed,
        reportLoading: false,
        historySaved: false,
        historyError: null,
      ),
    );
    final record = _recordFor(
      outcome: NmapScanOutcome.cancelled,
      exitCode: null,
      finishedAt: finishedAt,
      duration: elapsed,
    );
    if (record != null) unawaited(_persist(record));
  }

  /// Returns to the confirm step keeping the current configuration.
  void edit() {
    _stopAndCleanup();
    emit(
      state.copyWith(
        phase: NmapPhase.configuring,
        step: NmapStep.confirm,
        outcome: NmapRunOutcome.none,
        lines: const [],
        exitCode: null,
        startedAt: null,
        finishedAt: null,
        truncated: false,
        elapsed: null,
        report: null,
        reportError: null,
        reportLoading: false,
        view: NmapResultView.console,
        selectedHostIndex: 0,
        hostDetailOpen: false,
        historySaved: false,
        historyError: null,
      ),
    );
  }

  /// Resets the wizard for a brand-new scan.
  void newScan() {
    _stopAndCleanup();
    _targetTouched = false;
    final base = const NmapState.initial().copyWith(
      isRoot: state.isRoot,
      privilegeKnown: state.privilegeKnown,
    );
    emit(_rebuild(base));
    unawaited(_refreshLocalTarget());
  }

  /// Opens the wizard on the target step with [host]'s IP prefilled.
  void rescanHost(NmapHost host) {
    _stopAndCleanup();
    _targetTouched = true;
    final config = state.config.copyWith(targets: host.address);
    final base = const NmapState.initial().copyWith(
      config: config,
      isRoot: state.isRoot,
      privilegeKnown: state.privilegeKnown,
    );
    emit(_rebuild(base));
  }

  /// Applies a suggested follow-up scan and jumps to the confirmation step.
  void applySuggestion(NmapScanConfig config) {
    _stopAndCleanup();
    _targetTouched = true;
    final base = const NmapState.initial().copyWith(
      config: config,
      isRoot: state.isRoot,
      privilegeKnown: state.privilegeKnown,
      step: NmapStep.confirm,
    );
    emit(_rebuild(base));
  }

  /// Changes the active discoveries pane (list or topology) and closes the
  /// compact host detail so the selected pane is fully visible.
  void setResultPane(NmapResultPane pane) {
    showResultPane(pane);
  }

  /// Opens the discoveries view on [pane], even from the console.
  void showResultPane(NmapResultPane pane) {
    if (!state.canShowResults) return;
    emit(
      state.copyWith(
        view: NmapResultView.results,
        resultPane: pane,
        hostDetailOpen: false,
      ),
    );
  }

  /// Shows the raw nmap console.
  void showConsole() {
    if (state.phase != NmapPhase.finished) return;
    emit(state.copyWith(view: NmapResultView.console, hostDetailOpen: false));
  }

  /// Shows the full-screen discoveries result.
  void showResults() {
    if (!state.canShowResults) return;
    emit(state.copyWith(view: NmapResultView.results, hostDetailOpen: false));
  }

  /// Selects a host in the results view. On compact screens the UI also opens
  /// the detail by calling [setHostDetailOpen].
  void selectHost(int index, {bool? openDetail}) {
    final hosts = state.reportHosts;
    if (state.phase != NmapPhase.finished ||
        state.view != NmapResultView.results ||
        hosts.isEmpty) {
      return;
    }
    final safe = index < 0
        ? 0
        : index >= hosts.length
        ? hosts.length - 1
        : index;
    emit(
      state.copyWith(
        selectedHostIndex: safe,
        hostDetailOpen: openDetail ?? state.hostDetailOpen,
      ),
    );
  }

  /// Moves the app bar selection to the previous host, wrapping around.
  void previousHost() {
    final hosts = state.reportHosts;
    if (hosts.isEmpty) return;
    final current = state.selectedHostNumber - 1;
    selectHost((current - 1 + hosts.length) % hosts.length);
  }

  /// Moves the app bar selection to the next host, wrapping around.
  void nextHost() {
    final hosts = state.reportHosts;
    if (hosts.isEmpty) return;
    final current = state.selectedHostNumber - 1;
    selectHost((current + 1) % hosts.length);
  }

  /// Opens or closes the compact host detail.
  void setHostDetailOpen(bool open) {
    if (state.phase != NmapPhase.finished ||
        state.view != NmapResultView.results ||
        state.hostDetailOpen == open) {
      return;
    }
    emit(state.copyWith(hostDetailOpen: open));
  }

  void _append(String text, {required bool isError}) {
    if (isClosed || state.phase != NmapPhase.running) return;
    final lines = [...state.lines, NmapConsoleLine(text, isError: isError)];
    var truncated = state.truncated;
    if (lines.length > maxOutputLines) {
      lines.removeRange(0, lines.length - maxOutputLines);
      truncated = true;
    }
    emit(state.copyWith(lines: lines, truncated: truncated));
  }

  void _onStall() {
    if (isClosed || state.phase != NmapPhase.running) return;
    _stalled = true;
    _append(
      'Sin actividad durante '
      '${Format.uptime(state.config.inactivityTimeout.inSeconds)}. '
      'Abortando el escaneo.',
      isError: true,
    );
    _session?.interrupt();
  }

  void _finish(int exitCode) {
    if (isClosed || state.phase != NmapPhase.running) return;
    final session = _session;
    final outcome = _cancelled
        ? NmapRunOutcome.cancelled
        : _stalled
        ? NmapRunOutcome.timedOut
        : exitCode == 0
        ? NmapRunOutcome.completed
        : NmapRunOutcome.failed;
    _session = null;
    _stalled = false;
    _cancelWatchdog();
    _cancelElapsedTimer();
    _cleanupSubscriptions();
    final finishedAt = DateTime.now();
    final elapsed = _elapsedUntil(finishedAt) ?? Duration.zero;
    final shouldParse = outcome != NmapRunOutcome.cancelled && session != null;
    final lines = outcome == NmapRunOutcome.timedOut
        ? [
            ...state.lines,
            NmapConsoleLine(
              'Sin actividad durante '
              '${Format.uptime(state.config.inactivityTimeout.inSeconds)}. '
              'Se conserva el reporte parcial.',
              isError: true,
            ),
          ]
        : state.lines;
    emit(
      state.copyWith(
        phase: NmapPhase.finished,
        outcome: outcome,
        lines: lines,
        exitCode: exitCode,
        finishedAt: finishedAt,
        elapsed: elapsed,
        reportLoading: shouldParse,
        historySaved: false,
        historyError: null,
      ),
    );

    final record = _recordFor(
      outcome: _scanOutcome(outcome),
      exitCode: exitCode,
      finishedAt: finishedAt,
      duration: elapsed,
    );
    if (shouldParse) {
      unawaited(_completeRun(session, record));
    }
  }

  Future<void> _completeRun(NmapSession session, NmapScanRecord? record) async {
    final report = await _parseReport(session);
    if (isClosed) return;
    final finalRecord = record?.withReport(report);
    if (finalRecord != null) await _persist(finalRecord);
  }

  Future<NmapScanReport?> _parseReport(NmapSession session) async {
    final xml = await session.reportXml;
    if (isClosed) return null;
    final canEmit = state.phase == NmapPhase.finished;

    if (xml == null || xml.trim().isEmpty) {
      if (canEmit) {
        emit(
          state.copyWith(
            reportLoading: false,
            reportError: state.outcome == NmapRunOutcome.completed
                ? 'No se pudo leer el reporte del escaneo.'
                : null,
          ),
        );
      }
      return null;
    }

    final output = _reportParser.parse(ParseNmapReportInput(xml));
    if (isClosed) return null;
    switch (output) {
      case ParseNmapReportSuccess(:final report):
        if (canEmit) {
          final hosts = report.visibleHosts;
          emit(
            state.copyWith(
              report: report,
              reportError: null,
              reportLoading: false,
              view: hosts.isEmpty
                  ? NmapResultView.console
                  : NmapResultView.results,
              selectedHostIndex: 0,
              hostDetailOpen: false,
            ),
          );
        }
        return report;
      case ParseNmapReportFailed(:final error):
        if (canEmit) {
          emit(
            state.copyWith(
              reportLoading: false,
              reportError: _reportMessage(error),
              view: NmapResultView.console,
            ),
          );
        }
        return null;
    }
  }

  Future<void> _persist(NmapScanRecord record) async {
    if (!isClosed && state.phase == NmapPhase.finished) {
      emit(state.copyWith(historyError: null));
    }
    final output = await _historyService.save(SaveNmapScanInput(record));
    if (isClosed || state.phase != NmapPhase.finished) return;
    switch (output) {
      case SaveNmapScanSuccess():
        emit(state.copyWith(historySaved: true, historyError: null));
      case SaveNmapScanFailed(:final error):
        emit(
          state.copyWith(
            historySaved: false,
            historyError: _historyMessage(error),
          ),
        );
    }
  }

  NmapScanRecord? _recordFor({
    required NmapScanOutcome outcome,
    required int? exitCode,
    required DateTime finishedAt,
    required Duration duration,
  }) {
    final command = state.command;
    final startedAt = state.startedAt;
    if (command == null || startedAt == null) return null;
    return NmapScanRecord(
      id: '${finishedAt.microsecondsSinceEpoch}',
      command: command.display,
      targets: command.targets,
      outcome: outcome,
      startedAt: startedAt,
      finishedAt: finishedAt,
      duration: duration,
      savedAt: DateTime.now(),
      exitCode: exitCode,
    );
  }

  NmapScanOutcome _scanOutcome(NmapRunOutcome outcome) {
    return switch (outcome) {
      NmapRunOutcome.completed => NmapScanOutcome.completed,
      NmapRunOutcome.cancelled => NmapScanOutcome.cancelled,
      NmapRunOutcome.timedOut => NmapScanOutcome.timedOut,
      NmapRunOutcome.failed || NmapRunOutcome.none => NmapScanOutcome.failed,
    };
  }

  String _historyMessage(AppError error) {
    if (error is CouldNotExecute && error.details != null) {
      return error.details!;
    }
    return 'No se pudo guardar el escaneo en el historial.';
  }

  Duration? _elapsedUntil(DateTime finishedAt) {
    final startedAt = state.startedAt;
    if (startedAt == null) return null;
    return finishedAt.difference(startedAt);
  }

  void _startElapsedTimer() {
    _cancelElapsedTimer();
    _elapsedTimer = Timer.periodic(elapsedTick, (_) => _tickElapsed());
  }

  void _tickElapsed() {
    if (isClosed || state.phase != NmapPhase.running) return;
    final startedAt = state.startedAt;
    if (startedAt == null) return;
    final elapsed = DateTime.now().difference(startedAt);
    emit(state.copyWith(elapsed: elapsed));
  }

  void _cancelElapsedTimer() {
    _elapsedTimer?.cancel();
    _elapsedTimer = null;
  }

  void _cancelWatchdog() {
    _watchdog?.cancel();
    _watchdog = null;
  }

  void _stopAndCleanup() {
    _cancelWatchdog();
    _cancelElapsedTimer();
    if (state.phase == NmapPhase.running) {
      _cancelled = true;
      _session?.stop();
    }
    _session = null;
    _cleanupSubscriptions();
  }

  void _cleanupSubscriptions() {
    _stdoutSubscription?.cancel();
    _stderrSubscription?.cancel();
    _stdoutSubscription = null;
    _stderrSubscription = null;
  }

  /// Replaces the default target with the device's own `/24` subnet.
  ///
  /// Failures are non-fatal: the structured default is kept so the wizard stays
  /// usable even when the system snapshot cannot be read.
  Future<void> _refreshLocalTarget() async {
    final service = _systemInfoService;
    if (service == null || _targetTouched) return;
    final output = await service.getSystemInfo(const GetSystemInfoInput());
    if (isClosed || _targetTouched || state.phase != NmapPhase.configuring) {
      return;
    }
    if (output is! GetSystemInfoSuccess) return;
    final target = NmapIpTarget.localSubnet(output.info.ipAddresses);
    if (target == null) return;
    emit(
      _rebuild(
        state.copyWith(
          config: state.config.copyWith(targets: target.formatted),
        ),
      ),
    );
  }

  NmapState _rebuild(NmapState base) {
    final output = _builder.build(
      BuildNmapCommandInput(config: base.config, useSudo: !base.isRoot),
    );
    return switch (output) {
      BuildNmapCommandSuccess(:final command) => base.copyWith(
        command: command,
        validationError: null,
      ),
      BuildNmapCommandFailed(:final error) => base.copyWith(
        command: null,
        validationError: _message(error),
      ),
    };
  }

  String _message(AppError error) {
    if (error is CouldNotExecute && error.details != null) {
      return error.details!;
    }
    return 'No se pudo preparar el escaneo.';
  }

  String _reportMessage(AppError error) {
    if (error is CouldNotExecute && error.details != null) {
      return error.details!;
    }
    return 'No se pudo leer el reporte del escaneo.';
  }

  @override
  Future<void> close() {
    _cancelWatchdog();
    _cancelElapsedTimer();
    _stopAndCleanup();
    return super.close();
  }
}
