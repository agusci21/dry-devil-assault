import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/integrations/process/i_process_runner.dart';
import 'package:dry_devil/modules/control_api/entities/control_argument_schema.dart';
import 'package:dry_devil/modules/control_api/entities/operation_descriptor.dart';
import 'package:dry_devil/modules/control_api/services/operations/i_control_operation.dart';

/// `system.ping`: link test against loopback, exposed to the control API.
final class SystemPingOperation implements IControlOperation {
  const SystemPingOperation(this._processRunner);

  final IProcessRunner _processRunner;

  static const _descriptor = ControlActionDescriptor(
    id: 'ping',
    label: 'Prueba de enlace',
    arguments: [
      ControlArgumentSchema(
        name: 'count',
        label: 'Paquetes',
        type: ControlArgumentType.integer,
        defaultValue: 3,
        min: 1,
        max: 10,
      ),
    ],
  );

  @override
  String get module => 'system';

  @override
  String get action => 'ping';

  @override
  ControlActionDescriptor get descriptor => _descriptor;

  /// Ping runs to completion and does not support cancellation.
  @override
  void cancel() {}

  @override
  Future<Result<Map<String, dynamic>>> execute(
    ControlOperationContext context,
  ) async {
    final countResult = context.arguments.integer(
      'count',
      fallback: 3,
      min: 1,
      max: 10,
    );
    if (countResult is Failure<int>) return Failure(countResult.error);
    final count = (countResult as Success<int>).value;
    return _run(context, count);
  }

  Future<Result<Map<String, dynamic>>> _run(
    ControlOperationContext context,
    int count,
  ) async {
    try {
      final result = await _processRunner.run('ping', [
        '-c',
        '$count',
        '127.0.0.1',
      ]);
      if (result.stdout.isNotEmpty) {
        context.emitOutput('stdout', result.stdout);
      }
      if (result.stderr.isNotEmpty) {
        context.emitOutput('stderr', result.stderr);
      }
      if (!result.isSuccess) {
        return Failure(
          CouldNotExecute('ping_failed', details: _details(result)),
        );
      }
      return Success({'exitCode': result.exitCode});
    } catch (error) {
      return Failure(CouldNotExecute('ping_failed', details: '$error'));
    }
  }

  String _details(CommandResult result) {
    final stderr = result.stderrTrimmed;
    return stderr.isEmpty ? 'exit ${result.exitCode}' : stderr;
  }
}
