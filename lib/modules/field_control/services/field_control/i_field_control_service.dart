import 'package:dry_devil/modules/field_control/services/field_control/input_output/read_status/read_field_status_input.dart';
import 'package:dry_devil/modules/field_control/services/field_control/input_output/read_status/read_field_status_output.dart';
import 'package:dry_devil/modules/field_control/services/field_control/input_output/run_action/run_field_action_input.dart';
import 'package:dry_devil/modules/field_control/services/field_control/input_output/run_action/run_field_action_output.dart';

/// Casos de uso de control de los servicios del equipo que consume la UI.
abstract interface class IFieldControlService {
  Future<ReadFieldStatusOutput> readStatus(ReadFieldStatusInput input);

  Future<RunFieldActionOutput> runAction(RunFieldActionInput input);
}
