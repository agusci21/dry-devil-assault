import 'package:dry_devil/modules/power/entities/power_action.dart';

/// Input for `IPowerService.runPowerAction`.
final class RunPowerActionInput {
  const RunPowerActionInput(this.action);

  /// Action requested by the operator.
  final PowerAction action;
}
