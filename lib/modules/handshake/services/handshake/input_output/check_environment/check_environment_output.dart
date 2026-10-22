import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/handshake/entities/hcx_command.dart';

/// Result of checking hcxdumptool/hcxpcapngtool and root privileges.
sealed class CheckHandshakeEnvironmentOutput {
  const CheckHandshakeEnvironmentOutput();
}

final class CheckHandshakeEnvironmentSuccess
    extends CheckHandshakeEnvironmentOutput {
  const CheckHandshakeEnvironmentSuccess({
    required this.toolInfo,
    required this.isRoot,
  });

  final HcxToolInfo toolInfo;
  final bool isRoot;
}

final class CheckHandshakeEnvironmentFailed
    extends CheckHandshakeEnvironmentOutput {
  const CheckHandshakeEnvironmentFailed(this.error);

  final AppError error;
}
