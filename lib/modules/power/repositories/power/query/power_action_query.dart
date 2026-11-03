import 'package:dry_devil/modules/power/entities/power_action.dart';

/// Query to run a power action (shutdown, reboot or app restart).
final class PowerActionQuery {
  const PowerActionQuery(this.action);

  /// Action to execute.
  final PowerAction action;
}
