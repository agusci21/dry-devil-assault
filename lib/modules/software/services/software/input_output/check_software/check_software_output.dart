import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/software/entities/software_tool.dart';

sealed class CheckSoftwareOutput {
  const CheckSoftwareOutput();
}

final class CheckSoftwareSuccess extends CheckSoftwareOutput {
  const CheckSoftwareSuccess(this.report);

  final SoftwareReport report;
}

final class CheckSoftwareFailed extends CheckSoftwareOutput {
  const CheckSoftwareFailed(this.error);

  final AppError error;
}
