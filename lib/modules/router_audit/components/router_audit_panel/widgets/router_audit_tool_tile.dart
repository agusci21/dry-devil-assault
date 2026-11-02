import 'package:flutter/material.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/entities/router_audit_tool.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';

/// Tarjeta táctil de una [RouterAuditTool] con su disponibilidad.
final class RouterAuditToolTile extends StatelessWidget {
  const RouterAuditToolTile({
    super.key,
    required this.tool,
    required this.installed,
    required this.selected,
    required this.enabled,
    required this.onTap,
  });

  final RouterAuditTool tool;
  final bool installed;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;

  Color get _background {
    if (!installed) return AppColors.warning.withValues(alpha: 0.14);
    if (!tool.integrated) return AppColors.surfaceAlt;
    if (selected) return AppColors.primary.withValues(alpha: 0.12);
    return AppColors.surfaceAlt;
  }

  Color get _border {
    if (!installed) return AppColors.warning;
    if (!tool.integrated) return AppColors.border;
    if (selected) return AppColors.primary;
    return AppColors.border;
  }

  IconData get _icon => switch (tool) {
    RouterAuditTool.http => Icons.http,
    RouterAuditTool.nmap => Icons.radar,
    RouterAuditTool.nuclei => Icons.rule,
    RouterAuditTool.webdriver => Icons.public,
    RouterAuditTool.hydra => Icons.password,
    RouterAuditTool.routersploit => Icons.router_outlined,
    RouterAuditTool.zap => Icons.security,
    RouterAuditTool.openvas => Icons.biotech_outlined,
  };

  String get _statusLabel {
    if (!installed) return '(Requiere instalar software)';
    if (!tool.integrated) return 'Integración pendiente';
    return 'Disponible';
  }

  Color get _statusColor {
    if (!installed) return AppColors.warning;
    if (!tool.integrated) return AppColors.textSecondary;
    return AppColors.success;
  }

  String get _hint {
    if (!installed) return tool.installHint;
    if (!tool.integrated) return 'Disponible en una integración posterior';
    return 'Listo para ejecutar';
  }

  @override
  Widget build(BuildContext context) {
    final iconColor = !installed
        ? AppColors.warning
        : selected
        ? AppColors.primary
        : AppColors.textSecondary;

    return Semantics(
      button: enabled,
      selected: selected,
      child: Material(
        color: _background,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          onTap: enabled ? onTap : null,
          borderRadius: BorderRadius.circular(12),
          child: Container(
            constraints: const BoxConstraints(minHeight: 56),
            padding: const EdgeInsets.symmetric(
              horizontal: DdSpacing.md,
              vertical: DdSpacing.sm,
            ),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: _border, width: selected ? 2 : 1),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                SizedBox(
                  width: 32,
                  height: 32,
                  child: Icon(_icon, color: iconColor, size: 24),
                ),
                const SizedBox(width: DdSpacing.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      DdText(
                        tool.label,
                        variant: DdTextVariant.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      DdText(
                        tool.description,
                        variant: DdTextVariant.caption,
                        color: AppColors.textSecondary,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      DdText(
                        _statusLabel,
                        variant: DdTextVariant.caption,
                        color: _statusColor,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      DdText(
                        _hint,
                        variant: DdTextVariant.caption,
                        color: AppColors.textSecondary,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
