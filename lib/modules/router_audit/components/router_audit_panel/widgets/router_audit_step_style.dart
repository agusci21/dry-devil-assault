import 'package:flutter/material.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/modules/router_audit/entities/router_audit_step.dart';

/// Presentación (texto y colores) de cada [RouterAuditStepStatus].
extension RouterAuditStepStatusStyle on RouterAuditStepStatus {
  /// Etiqueta corta para tabs, chips y resúmenes.
  String get label => switch (this) {
    RouterAuditStepStatus.pending => 'Pendiente',
    RouterAuditStepStatus.running => 'Ejecutando',
    RouterAuditStepStatus.accessFound => 'Acceso encontrado',
    RouterAuditStepStatus.noAccess => 'Sin acceso',
    RouterAuditStepStatus.failed => 'Error',
    RouterAuditStepStatus.notInstalled => 'No instalada',
    RouterAuditStepStatus.integrationPending => 'Integración pendiente',
    RouterAuditStepStatus.skipped => 'Omitida',
  };

  /// Color de texto/indicador del estado.
  Color get color => switch (this) {
    RouterAuditStepStatus.pending => AppColors.textSecondary,
    RouterAuditStepStatus.running => AppColors.info,
    RouterAuditStepStatus.accessFound => AppColors.success,
    RouterAuditStepStatus.noAccess => AppColors.warning,
    RouterAuditStepStatus.failed => AppColors.danger,
    RouterAuditStepStatus.notInstalled => AppColors.warning,
    RouterAuditStepStatus.integrationPending => AppColors.textSecondary,
    RouterAuditStepStatus.skipped => AppColors.textSecondary.withValues(
      alpha: 0.7,
    ),
  };

  /// Fondo tenue que acompaña al color del estado.
  Color get background => switch (this) {
    RouterAuditStepStatus.pending => AppColors.surfaceAlt,
    RouterAuditStepStatus.running => AppColors.info.withValues(alpha: 0.18),
    RouterAuditStepStatus.accessFound => AppColors.success.withValues(
      alpha: 0.18,
    ),
    RouterAuditStepStatus.noAccess => AppColors.warning.withValues(alpha: 0.16),
    RouterAuditStepStatus.failed => AppColors.danger.withValues(alpha: 0.16),
    RouterAuditStepStatus.notInstalled => AppColors.warning.withValues(
      alpha: 0.22,
    ),
    RouterAuditStepStatus.integrationPending => AppColors.surfaceAlt,
    RouterAuditStepStatus.skipped => AppColors.surface,
  };
}
