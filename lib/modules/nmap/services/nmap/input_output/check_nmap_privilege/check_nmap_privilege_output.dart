import 'package:dry_devil/core/errors/app_error.dart';

/// Result of checking root privileges.
sealed class CheckNmapPrivilegeOutput {
  const CheckNmapPrivilegeOutput();
}

final class CheckNmapPrivilegeSuccess extends CheckNmapPrivilegeOutput {
  const CheckNmapPrivilegeSuccess(this.isRoot);

  final bool isRoot;
}

final class CheckNmapPrivilegeFailed extends CheckNmapPrivilegeOutput {
  const CheckNmapPrivilegeFailed(this.error);

  final AppError error;
}
