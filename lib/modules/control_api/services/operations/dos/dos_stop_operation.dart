import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/control_api/entities/operation_descriptor.dart';
import 'package:dry_devil/modules/control_api/services/operations/i_control_operation.dart';
import 'package:dry_devil/modules/dos/services/i_dos_service.dart';
import 'package:dry_devil/modules/dos/services/input_output/stop_dos_attack/stop_dos_attack_input.dart';
import 'package:dry_devil/modules/dos/services/input_output/stop_dos_attack/stop_dos_attack_output.dart';

/// `dos.stop`: stops the active DoS run, if any.
final class DosStopOperation implements IControlOperation {
  const DosStopOperation(this._service);

  final IDosService _service;

  static const _descriptor = ControlActionDescriptor(
    id: 'stop',
    label: 'Detener prueba DoS',
  );

  @override
  String get module => 'dos';

  @override
  String get action => 'stop';

  @override
  ControlActionDescriptor get descriptor => _descriptor;

  /// Stopping is already the cancellation path.
  @override
  void cancel() {}

  @override
  Future<Result<Map<String, dynamic>>> execute(
    ControlOperationContext context,
  ) async {
    final output = await _service.stop(
      const StopDosAttackInput(sessionId: null),
    );
    return switch (output) {
      StopDosAttackSuccess(:final outcome, :final exitCode) => Success({
        'outcome': outcome.name,
        'exitCode': exitCode,
      }),
      StopDosAttackFailed(:final error) => Failure(error),
    };
  }
}
