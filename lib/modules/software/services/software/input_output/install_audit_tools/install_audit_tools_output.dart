// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/software/entities/software_tool.dart';

sealed class InstallAuditToolsOutput {
  const InstallAuditToolsOutput();
}

final class InstallAuditToolsSuccess extends InstallAuditToolsOutput {
  const InstallAuditToolsSuccess(this.report);

  final SoftwareReport report;
}

final class InstallAuditToolsFailed extends InstallAuditToolsOutput {
  const InstallAuditToolsFailed(this.error);

  final AppError error;
}
