// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:dry_devil/modules/software/entities/audit_tool.dart';

final class InstallAuditToolsInput {
  const InstallAuditToolsInput(this.tools);

  final List<AuditToolId> tools;
}
