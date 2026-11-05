import 'package:dry_devil/core/errors/app_error.dart';

/// Result of running an action on a field service.
sealed class RunFieldActionOutput {
  const RunFieldActionOutput();
}

final class RunFieldActionSuccess extends RunFieldActionOutput {
  const RunFieldActionSuccess();
}

final class RunFieldActionFailed extends RunFieldActionOutput {
  const RunFieldActionFailed(this.error);

  final AppError error;
}
