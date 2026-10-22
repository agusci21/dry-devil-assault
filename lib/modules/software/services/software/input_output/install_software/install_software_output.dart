import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/software/entities/software_tool.dart';

sealed class InstallSoftwareOutput {
  const InstallSoftwareOutput();
}

final class InstallSoftwareSuccess extends InstallSoftwareOutput {
  const InstallSoftwareSuccess(this.report);

  final SoftwareReport report;
}

final class InstallSoftwareFailed extends InstallSoftwareOutput {
  const InstallSoftwareFailed(this.error);

  final AppError error;
}
