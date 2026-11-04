import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/remote_control/entities/bt_shell_status.dart';

/// Result of reading the Bluetooth shell unit status.
sealed class ReadBtShellStatusOutput {
  const ReadBtShellStatusOutput();
}

final class ReadBtShellStatusSuccess extends ReadBtShellStatusOutput {
  const ReadBtShellStatusSuccess(this.status);

  final BtShellStatus status;
}

final class ReadBtShellStatusFailed extends ReadBtShellStatusOutput {
  const ReadBtShellStatusFailed(this.error);

  final AppError error;
}
