import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_alert.dart';
import 'package:dry_devil/core/widgets/dd_button.dart';
import 'package:dry_devil/core/widgets/dd_icon_button.dart';
import 'package:dry_devil/core/widgets/dd_panel.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';
import 'package:dry_devil/infrastructure/ioc_manager.dart';
import 'package:dry_devil/modules/software/components/software_requirements_panel/cubit/software_requirements_cubit.dart';
import 'package:dry_devil/modules/software/components/software_requirements_panel/cubit/software_requirements_state.dart';
import 'package:dry_devil/modules/software/entities/software_tool.dart';

/// Home card that validates and installs the native auditing tools.
final class SoftwareRequirementsPanel extends StatefulWidget {
  const SoftwareRequirementsPanel({super.key, this.cubit});

  final SoftwareRequirementsCubit? cubit;

  @override
  State<SoftwareRequirementsPanel> createState() =>
      _SoftwareRequirementsPanelState();
}

class _SoftwareRequirementsPanelState extends State<SoftwareRequirementsPanel> {
  late final SoftwareRequirementsCubit _cubit =
      widget.cubit ?? IoCManager.get<SoftwareRequirementsCubit>();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _cubit.load();
    });
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<SoftwareRequirementsCubit, SoftwareRequirementsState>(
      bloc: _cubit,
      builder: (context, state) {
        return DdPanel(
          title: 'Software requerido',
          child: switch (state) {
            SoftwareRequirementsInitial() ||
            SoftwareRequirementsLoading() => const DdText(
              'Comprobando software…',
              variant: DdTextVariant.body,
              color: AppColors.textSecondary,
            ),
            SoftwareRequirementsFailed(:final error) => DdAlert(
              message: 'No se pudo comprobar el software: ${error.message}',
              onRetry: _cubit.load,
            ),
            SoftwareRequirementsLoaded() => _LoadedView(
              state: state,
              cubit: _cubit,
            ),
          },
        );
      },
    );
  }
}

class _LoadedView extends StatelessWidget {
  const _LoadedView({required this.state, required this.cubit});

  final SoftwareRequirementsLoaded state;
  final SoftwareRequirementsCubit cubit;

  @override
  Widget build(BuildContext context) {
    final report = state.report;
    final missing = report.missing;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(
              report.allInstalled ? Icons.check_circle : Icons.warning_amber,
              color: report.allInstalled
                  ? AppColors.success
                  : AppColors.warning,
              size: 20,
            ),
            const SizedBox(width: DdSpacing.xs),
            Expanded(
              child: DdText(
                report.allInstalled
                    ? 'Todo el software está instalado.'
                    : 'Faltan ${missing.length} herramientas.',
                variant: DdTextVariant.label,
                color: report.allInstalled
                    ? AppColors.success
                    : AppColors.warning,
                maxLines: 2,
              ),
            ),
            DdIconButton(
              icon: Icons.refresh,
              size: 40,
              onPressed: state.installing ? null : cubit.load,
            ),
          ],
        ),
        const SizedBox(height: DdSpacing.xs),
        for (final tool in report.tools) _ToolRow(tool: tool),
        if (!report.hcxtoolsVersionsMatch) ...[
          const SizedBox(height: DdSpacing.sm),
          const DdAlert(
            message: 'hcxdumptool y hcxpcapngtool tienen versiones distintas; '
                'conviene instalar versiones emparejadas.',
          ),
        ],
        if (state.installError != null) ...[
          const SizedBox(height: DdSpacing.sm),
          DdAlert(
            message: 'No se pudo instalar: ${state.installError!.message}',
          ),
        ],
        if (state.message != null) ...[
          const SizedBox(height: DdSpacing.sm),
          DdText(
            state.message!,
            variant: DdTextVariant.caption,
            color: report.allInstalled
                ? AppColors.success
                : AppColors.warning,
          ),
        ],
        if (missing.isNotEmpty) ...[
          const SizedBox(height: DdSpacing.sm),
          DdText(
            'Paquetes: ${report.missingPackages.join(', ')}',
            variant: DdTextVariant.caption,
            color: AppColors.textSecondary,
          ),
          const SizedBox(height: DdSpacing.xs),
          DdButton(
            label: state.installing
                ? 'Instalando…'
                : 'Instalar software faltante',
            icon: Icons.download,
            onPressed: state.installing ? null : cubit.install,
          ),
          if (state.installing) ...[
            const SizedBox(height: DdSpacing.xs),
            const DdText(
              'Instalando desde apt. Puede tardar varios minutos.',
              variant: DdTextVariant.caption,
              color: AppColors.info,
            ),
          ],
          const SizedBox(height: DdSpacing.xs),
          const DdText(
            'Requiere root y conexión a Internet.',
            variant: DdTextVariant.caption,
            color: AppColors.textSecondary,
          ),
        ],
      ],
    );
  }
}

class _ToolRow extends StatelessWidget {
  const _ToolRow({required this.tool});

  final SoftwareTool tool;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Icon(
            tool.installed ? Icons.check : Icons.close,
            size: 16,
            color: tool.installed ? AppColors.success : AppColors.danger,
          ),
          const SizedBox(width: DdSpacing.xs),
          Expanded(
            child: DdText(
              tool.id.label,
              variant: DdTextVariant.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: DdSpacing.xs),
          Expanded(
            child: DdText(
              tool.installed
                  ? (tool.version ?? 'Instalado')
                  : 'No instalado',
              variant: DdTextVariant.caption,
              color: tool.installed
                  ? AppColors.textSecondary
                  : AppColors.danger,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.end,
            ),
          ),
        ],
      ),
    );
  }
}
