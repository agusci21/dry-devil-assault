import 'package:dry_devil/modules/power/services/power/input_output/run_power_action/run_power_action_input.dart';
import 'package:dry_devil/modules/power/services/power/input_output/run_power_action/run_power_action_output.dart';

/// Casos de uso de energía (apagar/reiniciar) que consume el cubit del dial.
abstract interface class IPowerService {
  Future<RunPowerActionOutput> runPowerAction(RunPowerActionInput input);
}
