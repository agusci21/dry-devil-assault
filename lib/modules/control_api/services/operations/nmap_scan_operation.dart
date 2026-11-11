import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/control_api/entities/control_argument_schema.dart';
import 'package:dry_devil/modules/control_api/entities/operation_descriptor.dart';
import 'package:dry_devil/modules/control_api/services/operations/i_control_operation.dart';
import 'package:dry_devil/modules/nmap/entities/nmap_command.dart';
import 'package:dry_devil/modules/nmap/entities/nmap_scan_config.dart';
import 'package:dry_devil/modules/nmap/services/command_builder/i_nmap_command_builder.dart';
import 'package:dry_devil/modules/nmap/services/command_builder/input_output/build_nmap_command_input.dart';
import 'package:dry_devil/modules/nmap/services/command_builder/input_output/build_nmap_command_output.dart';
import 'package:dry_devil/modules/nmap/services/nmap_run/i_nmap_run_service.dart';
import 'package:dry_devil/modules/nmap/services/nmap_run/input_output/run_nmap_scan_input.dart';
import 'package:dry_devil/modules/nmap/services/nmap_run/input_output/run_nmap_scan_output.dart';

/// `nmap.scan`: headless network scan exposed to the control API.
final class NmapScanOperation implements IControlOperation {
  NmapScanOperation({
    required INmapRunService runService,
    required INmapCommandBuilder commandBuilder,
  }) : _runService = runService,
       _commandBuilder = commandBuilder;

  final INmapRunService _runService;
  final INmapCommandBuilder _commandBuilder;

  static const _defaultTarget = '192.168.1.0/24';

  static const _descriptor = ControlActionDescriptor(
    id: 'scan',
    label: 'Escaneo de red',
    arguments: [
      ControlArgumentSchema(
        name: 'target',
        label: 'Objetivo (IP o CIDR)',
        type: ControlArgumentType.string,
        required: true,
        defaultValue: _defaultTarget,
      ),
      ControlArgumentSchema(
        name: 'osDetection',
        label: 'Detección de SO',
        type: ControlArgumentType.boolean,
        defaultValue: false,
      ),
      ControlArgumentSchema(
        name: 'extra',
        label: 'Argumentos extra',
        type: ControlArgumentType.string,
        defaultValue: '',
      ),
    ],
  );

  @override
  String get module => 'nmap';

  @override
  String get action => 'scan';

  @override
  ControlActionDescriptor get descriptor => _descriptor;

  /// Stops the active scan, if any. The server calls this on `cancel`.
  @override
  void cancel() => _runService.cancel();

  @override
  Future<Result<Map<String, dynamic>>> execute(
    ControlOperationContext context,
  ) async {
    final targetResult = context.arguments.string(
      'target',
      fallback: _defaultTarget,
    );
    return switch (targetResult) {
      Failure<String>(:final error) => Failure(error),
      Success<String>(:final value) => _execute(context, value),
    };
  }

  Future<Result<Map<String, dynamic>>> _execute(
    ControlOperationContext context,
    String rawTarget,
  ) async {
    final target = rawTarget.trim();
    if (target.isEmpty) {
      return const Failure(InvalidOperation('invalid_argument:target'));
    }

    final osResult = context.arguments.boolean('osDetection');
    if (osResult is Failure<bool>) return Failure(osResult.error);
    final osDetection = (osResult as Success<bool>).value;

    final extraResult = context.arguments.string('extra', fallback: '');
    if (extraResult is Failure<String>) return Failure(extraResult.error);
    final extraTokens = _extraTokens((extraResult as Success<String>).value);
    if (extraTokens is Failure<List<String>>) return Failure(extraTokens.error);
    final config = NmapScanConfig(
      targets: target,
      detectionFlags: osDetection
          ? const {NmapDetectionFlag.osDetection}
          : const {},
    );
    final built = _commandBuilder.build(
      BuildNmapCommandInput(config: config, useSudo: false),
    );
    return switch (built) {
      BuildNmapCommandFailed(:final error) => Failure(error),
      BuildNmapCommandSuccess(:final command) => _run(
        context,
        _withExtra(command, (extraTokens as Success<List<String>>).value),
        config.inactivityTimeout,
      ),
    };
  }

  /// Parte `extra` en tokens y los valida. Los argumentos se pasan como argv
  /// (sin shell), pero se rechazan metacaracteres igual.
  Result<List<String>> _extraTokens(String raw) {
    final text = raw.trim();
    if (text.isEmpty) return const Success(<String>[]);
    final tokens = text.split(RegExp(r'\s+'));
    if (tokens.length > 20) {
      return const Failure(InvalidOperation('invalid_argument:extra'));
    }
    final allowed = RegExp(r'^[A-Za-z0-9_.:/,=+\-\[\]]+$');
    for (final token in tokens) {
      if (!allowed.hasMatch(token)) {
        return const Failure(InvalidOperation('invalid_argument:extra'));
      }
    }
    return Success(tokens);
  }

  NmapCommand _withExtra(NmapCommand base, List<String> extra) {
    if (extra.isEmpty) return base;
    return NmapCommand(
      executable: base.executable,
      arguments: [...base.arguments, ...extra],
      tokens: base.tokens,
      segments: base.segments,
      summary: '${base.summary} ${extra.join(' ')}'.trim(),
      isSudo: base.isSudo,
      targets: base.targets,
    );
  }

  Future<Result<Map<String, dynamic>>> _run(
    ControlOperationContext context,
    NmapCommand command,
    Duration timeout,
  ) async {
    try {
      final output = await _runService.run(
        RunNmapScanInput(
          command: command,
          origin: 'remote',
          timeout: timeout,
          onLine: (line) => context.emitOutput('stdout', '$line\n'),
        ),
      );
      return switch (output) {
        RunNmapScanSuccess(:final report, :final exitCode, :final timedOut) =>
          Success({
            'hosts': report?.hosts.length ?? 0,
            'exitCode': exitCode,
            'timedOut': timedOut,
          }),
        RunNmapScanFailed(:final error) => Failure(error),
      };
    } catch (error) {
      return Failure(CouldNotExecute('nmap_scan_failed', details: '$error'));
    }
  }
}
