import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/entities/router_audit_tool.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';
import 'package:dry_devil/modules/router_audit/components/router_audit_panel/cubit/router_audit_cubit.dart';
import 'package:dry_devil/modules/router_audit/components/router_audit_panel/cubit/router_audit_state.dart';
import 'package:dry_devil/modules/router_audit/components/router_audit_panel/widgets/router_audit_console.dart';
import 'package:dry_devil/modules/router_audit/components/router_audit_panel/widgets/router_audit_step_style.dart';
import 'package:dry_devil/modules/router_audit/entities/router_audit_step.dart';

/// Vista de ejecución: consola en vivo del paso activo.
final class RouterAuditRunView extends StatelessWidget {
  const RouterAuditRunView({super.key, required this.cubit});

  final RouterAuditCubit cubit;

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<RouterAuditCubit, RouterAuditState>(
      bloc: cubit,
      builder: (context, state) {
        final step = state.activeStep;
        if (step == null) return const SizedBox.shrink();

        final tool = step.tool;
        final headline = switch (step.status) {
          RouterAuditStepStatus.pending => '${tool.label} · Pendiente',
          RouterAuditStepStatus.running => 'Escaneando con ${tool.label}…',
          RouterAuditStepStatus.accessFound =>
            'Acceso encontrado con ${tool.label}',
          RouterAuditStepStatus.noAccess => '${tool.label} no logró acceso',
          RouterAuditStepStatus.failed => '${tool.label} falló',
          RouterAuditStepStatus.notInstalled =>
            '${tool.label} · Requiere instalar software',
          RouterAuditStepStatus.integrationPending =>
            '${tool.label} · Integración pendiente',
          RouterAuditStepStatus.skipped => '${tool.label} · Omitida',
        };
        final detail =
            step.summary ??
            (step.status == RouterAuditStepStatus.notInstalled
                ? tool.installHint
                : tool.description);

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: RouterAuditConsole(
                lines: step.logs,
                truncated: step.truncated,
                statusLabel: headline,
                statusDetail: detail,
                statusColor: step.status.color,
                statusLoading: step.status == RouterAuditStepStatus.running,
              ),
            ),
            const SizedBox(height: DdSpacing.xs),
            DdText(
              state.finished
                  ? 'Finalizada · ${state.steps.length} pasos · '
                        '${state.result?.findings.length ?? 0} hallazgo(s) · '
                        'Tocá las pestañas para revisar cada herramienta.'
                  : 'Paso ${state.activeStepIndex + 1} de '
                        '${state.steps.length} · Tocá las pestañas del '
                        'encabezado para ver otra herramienta.',
              variant: DdTextVariant.caption,
              color: AppColors.textSecondary,
            ),
          ],
        );
      },
    );
  }
}
