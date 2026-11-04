import 'package:dry_devil/core/errors/app_error.dart';

/// Result of enabling or disabling the Bluetooth shell unit.
sealed class SetBtShellEnabledOutput {
  const SetBtShellEnabledOutput();
}

final class SetBtShellEnabledSuccess extends SetBtShellEnabledOutput {
  const SetBtShellEnabledSuccess();
}

final class SetBtShellEnabledFailed extends SetBtShellEnabledOutput {
  const SetBtShellEnabledFailed(this.error);

  final AppError error;
}
