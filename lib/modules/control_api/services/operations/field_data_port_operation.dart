import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/control_api/entities/control_argument_schema.dart';
import 'package:dry_devil/modules/control_api/entities/operation_descriptor.dart';
import 'package:dry_devil/modules/control_api/services/operations/i_control_operation.dart';
import 'package:dry_devil/modules/field_control/entities/field_service.dart';
import 'package:dry_devil/modules/field_control/services/field_control/i_field_control_service.dart';
import 'package:dry_devil/modules/field_control/services/field_control/input_output/read_status/read_field_status_input.dart';
import 'package:dry_devil/modules/field_control/services/field_control/input_output/read_status/read_field_status_output.dart';
import 'package:dry_devil/modules/field_control/services/field_control/input_output/run_action/run_field_action_input.dart';
import 'package:dry_devil/modules/field_control/services/field_control/input_output/run_action/run_field_action_output.dart';

/// `field.data_port`: cambia el modo del único puerto USB de datos.
final class FieldDataPortOperation implements IControlOperation {
  const FieldDataPortOperation(this._service);

  final IFieldControlService _service;

  static const _descriptor = ControlActionDescriptor(
    id: 'data_port',
    label: 'Puerto de datos USB',
    arguments: [
      ControlArgumentSchema(
        name: 'mode',
        label: 'Modo',
        type: ControlArgumentType.enumeration,
        required: true,
        choices: ['gadget', 'host'],
      ),
    ],
  );

  @override
  String get module => 'field';

  @override
  String get action => 'data_port';

  @override
  ControlActionDescriptor get descriptor => _descriptor;

  /// La acción corre hasta terminar y no admite cancelación.
  @override
  void cancel() {}

  @override
  Future<Result<Map<String, dynamic>>> execute(
    ControlOperationContext context,
  ) async {
    final modeResult = context.arguments.string('mode');
    if (modeResult is Failure<String>) return Failure(modeResult.error);
    final mode = (modeResult as Success<String>).value;
    if (mode != 'gadget' && mode != 'host') {
      return Failure(const InvalidOperation('invalid_argument:mode'));
    }

    try {
      final output = await _service.runAction(
        RunFieldActionInput(service: FieldService.dataPort, action: mode),
      );
      if (output is RunFieldActionFailed) return Failure(output.error);

      final status = await _service.readStatus(
        const ReadFieldStatusInput(FieldService.dataPort),
      );
      if (status is ReadFieldStatusSuccess) {
        return Success({
          'mode': status.status.mode,
          'reboot_required': status.status.rebootRequired,
        });
      }
      return Success({'mode': mode, 'reboot_required': true});
    } catch (error) {
      return Failure(
        CouldNotExecute('field_data_port_failed', details: '$error'),
      );
    }
  }
}
