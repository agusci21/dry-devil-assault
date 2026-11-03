import 'package:dry_devil/core/errors/app_error.dart';

/// Result of running a power action.
sealed class RunPowerActionOutput {
  const RunPowerActionOutput();
}

final class RunPowerActionSuccess extends RunPowerActionOutput {
  const RunPowerActionSuccess();
}

final class RunPowerActionFailed extends RunPowerActionOutput {
  const RunPowerActionFailed(this.error);

  final AppError error;
}
