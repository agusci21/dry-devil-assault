import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_tool_info.dart';

/// Result of checking the capture tools and root privileges.
sealed class CheckHandshakeEnvironmentOutput {
  const CheckHandshakeEnvironmentOutput();
}

final class CheckHandshakeEnvironmentSuccess
    extends CheckHandshakeEnvironmentOutput {
  const CheckHandshakeEnvironmentSuccess({
    required this.toolInfo,
    required this.isRoot,
  });

  final HandshakeToolInfo toolInfo;
  final bool isRoot;
}

final class CheckHandshakeEnvironmentFailed
    extends CheckHandshakeEnvironmentOutput {
  const CheckHandshakeEnvironmentFailed(this.error);

  final AppError error;
}
