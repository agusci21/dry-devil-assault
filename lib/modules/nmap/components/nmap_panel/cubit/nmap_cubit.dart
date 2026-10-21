import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/nmap/components/nmap_panel/cubit/nmap_state.dart';
import 'package:dry_devil/modules/nmap/entities/nmap_scan_config.dart';
import 'package:dry_devil/modules/nmap/entities/nmap_session.dart';
import 'package:dry_devil/modules/nmap/services/command_builder/i_nmap_command_builder.dart';
import 'package:dry_devil/modules/nmap/services/command_builder/input_output/build_nmap_command_input.dart';
import 'package:dry_devil/modules/nmap/services/command_builder/input_output/build_nmap_command_output.dart';
import 'package:dry_devil/modules/nmap/services/nmap/i_nmap_service.dart';
import 'package:dry_devil/modules/nmap/services/nmap/input_output/check_nmap_privilege/check_nmap_privilege_input.dart';
import 'package:dry_devil/modules/nmap/services/nmap/input_output/check_nmap_privilege/check_nmap_privilege_output.dart';
import 'package:dry_devil/modules/nmap/services/nmap/input_output/start_nmap_scan/start_nmap_scan_input.dart';
import 'package:dry_devil/modules/nmap/services/nmap/input_output/start_nmap_scan/start_nmap_scan_output.dart';

/// Coordinates the Nmap wizard, command preview and live console.
final class NmapCubit extends Cubit<NmapState> {
  NmapCubit({
    required INmapService service,
    required INmapCommandBuilder builder,
  }) : _service = service,
       _builder = builder,
       super(const NmapState.initial());

  /// Keeps the output bounded on the 512 MB target.
  static const int maxOutputLines = 2000;

  final INmapService _service;
  final INmapCommandBuilder _builder;

  NmapSession? _session;
  StreamSubscription<String>? _stdoutSubscription;
  StreamSubscription<String>? _stderrSubscription;
  bool _initialized = false;
  bool _starting = false;
  bool _cancelled = false;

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
  }

  /// Applies a new configuration and rebuilds the preview.
  void updateConfig(NmapScanConfig config) {
    if (state.phase != NmapPhase.configuring) return;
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

    final output = await _service.start(StartNmapScanInput(command));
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
          ),
        );
        final stdoutSubscription = session.stdoutLines.listen(
          (line) => _append(line, isError: false),
        );
        final stderrSubscription = session.stderrLines.listen(
          (line) => _append(line, isError: true),
        );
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
          ),
        );
    }
    _starting = false;
  }

  /// Stops the running process, if any.
  void stop() {
    if (state.phase != NmapPhase.running) return;
    _cancelled = true;
    _session?.stop();
    _session = null;
    _cleanupSubscriptions();
    emit(
      state.copyWith(
        phase: NmapPhase.finished,
        outcome: NmapRunOutcome.cancelled,
        finishedAt: DateTime.now(),
      ),
    );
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
      ),
    );
  }

  /// Resets the wizard for a brand-new scan.
  void newScan() {
    _stopAndCleanup();
    final base = const NmapState.initial().copyWith(
      isRoot: state.isRoot,
      privilegeKnown: state.privilegeKnown,
    );
    emit(_rebuild(base));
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

  void _finish(int exitCode) {
    if (isClosed || state.phase != NmapPhase.running) return;
    final outcome = _cancelled
        ? NmapRunOutcome.cancelled
        : exitCode == 0
        ? NmapRunOutcome.completed
        : NmapRunOutcome.failed;
    _session = null;
    _cleanupSubscriptions();
    emit(
      state.copyWith(
        phase: NmapPhase.finished,
        outcome: outcome,
        exitCode: exitCode,
        finishedAt: DateTime.now(),
      ),
    );
  }

  void _stopAndCleanup() {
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

  @override
  Future<void> close() {
    _stopAndCleanup();
    return super.close();
  }
}
