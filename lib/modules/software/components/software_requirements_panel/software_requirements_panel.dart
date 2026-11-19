import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_alert.dart';
import 'package:dry_devil/core/widgets/dd_button.dart';
import 'package:dry_devil/core/widgets/dd_divider.dart';
import 'package:dry_devil/core/widgets/dd_expansion_panel.dart';
import 'package:dry_devil/core/widgets/dd_icon_button.dart';
import 'package:dry_devil/core/entities/router_audit_tool.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';
import 'package:dry_devil/infrastructure/ioc_manager.dart';
import 'package:dry_devil/modules/software/components/software_requirements_panel/cubit/software_requirements_cubit.dart';
import 'package:dry_devil/modules/software/components/software_requirements_panel/cubit/software_requirements_state.dart';
import 'package:dry_devil/modules/software/entities/audit_tool.dart';
import 'package:dry_devil/modules/software/entities/router_optional_software.dart';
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
        return DdExpansionPanel(
          title: 'Software requerido',
          icon: Icons.extension_outlined,
          initiallyExpanded: true,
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
    final requiredTools = [
      for (final tool in report.tools)
        if (!tool.id.isOptional) tool,
    ];
    final optionalWifi = [
      for (final tool in report.tools)
        if (tool.id.isOptional) tool,
    ];
    final auditTools = report.auditTools;
    final missingAudit = report.missingAuditTools;
    // Nuclei aparece en Router Audit y en Herramientas de auditoría. Cuando el
    // instalador descargable está disponible, se muestra una sola vez.
    final routerTools = [
      for (final tool in report.optionalRouterTools)
        if (!(auditTools.any((audit) => audit.id == AuditToolId.nuclei) &&
            tool.tool == RouterAuditTool.nuclei))
          tool,
    ];
    final hasOptional =
        optionalWifi.isNotEmpty ||
        routerTools.isNotEmpty ||
        auditTools.isNotEmpty;
    final busy = state.installing || state.installingAudit;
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
                    ? 'Todo el software requerido está instalado.'
                    : 'Faltan ${missing.length} herramientas requeridas.',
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
              onPressed: busy ? null : cubit.load,
            ),
          ],
        ),
        const SizedBox(height: DdSpacing.xs),
        for (final tool in requiredTools) _ToolRow(tool: tool),
        if (hasOptional) ...[
          const SizedBox(height: DdSpacing.sm),
          const DdDivider(),
          const SizedBox(height: DdSpacing.sm),
          const DdText('Software opcional', variant: DdTextVariant.label),
          const SizedBox(height: DdSpacing.xs),
          const DdText(
            'No es obligatorio para el arranque; se usa en funciones específicas.',
            variant: DdTextVariant.caption,
            color: AppColors.textSecondary,
          ),
          if (routerTools.isNotEmpty) ...[
            const SizedBox(height: DdSpacing.xs),
            const DdText(
              'Router Audit',
              variant: DdTextVariant.caption,
              color: AppColors.textSecondary,
            ),
            for (final tool in routerTools) _RouterOptionalRow(tool: tool),
          ],
          if (auditTools.isNotEmpty) ...[
            const SizedBox(height: DdSpacing.xs),
            const DdText(
              'Herramientas de auditoría',
              variant: DdTextVariant.caption,
              color: AppColors.textSecondary,
            ),
            for (final tool in auditTools)
              _AuditToolRow(
                tool: tool,
                enabled: !busy,
                installing: state.installingAuditTool == tool.id,
                onInstall: () => cubit.installAuditTool(tool.id),
              ),
            if (missingAudit.isNotEmpty) ...[
              const SizedBox(height: DdSpacing.xs),
              DdText(
                'Faltan ${missingAudit.length} de ${auditTools.length} '
                'herramientas de auditoría. Descargá cada una por separado.',
                variant: DdTextVariant.caption,
                color: AppColors.warning,
              ),
              if (state.installingAudit) ...[
                const SizedBox(height: DdSpacing.xs),
                const DdText(
                  'Descargando desde GitHub, pipx o ExploitDB. '
                  'Puede tardar varios minutos.',
                  variant: DdTextVariant.caption,
                  color: AppColors.info,
                ),
              ],
              const SizedBox(height: DdSpacing.xs),
              const DdText(
                'Requiere root o sudo sin contraseña y conexión a Internet.',
                variant: DdTextVariant.caption,
                color: AppColors.textSecondary,
              ),
            ],
          ],
          if (optionalWifi.isNotEmpty) ...[
            const SizedBox(height: DdSpacing.xs),
            const DdText(
              'WiFi',
              variant: DdTextVariant.caption,
              color: AppColors.textSecondary,
            ),
            for (final tool in optionalWifi) _ToolRow(tool: tool),
          ],
        ],
        if (!report.hcxtoolsVersionsMatch) ...[
          const SizedBox(height: DdSpacing.sm),
          const DdAlert(
            message:
                'hcxdumptool y hcxpcapngtool tienen versiones distintas; '
                'conviene instalar versiones emparejadas.',
          ),
        ],
        if (state.installError != null) ...[
          const SizedBox(height: DdSpacing.sm),
          DdAlert(
            message: 'No se pudo instalar: ${state.installError!.message}',
          ),
        ],
        if (state.auditInstallError != null) ...[
          const SizedBox(height: DdSpacing.sm),
          DdAlert(
            message:
                'No se pudieron descargar las herramientas de auditoría: '
                '${state.auditInstallError!.message}',
          ),
        ],
        if (state.message != null) ...[
          const SizedBox(height: DdSpacing.sm),
          DdText(
            state.message!,
            variant: DdTextVariant.caption,
            color: report.allInstalled && missingAudit.isEmpty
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
            onPressed: busy ? null : cubit.install,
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

class _RouterOptionalRow extends StatelessWidget {
  const _RouterOptionalRow({required this.tool});

  final RouterOptionalSoftware tool;

  @override
  Widget build(BuildContext context) {
    final installed = tool.installed;
    final integrated = tool.integrated;
    final icon = !installed
        ? Icons.warning_amber
        : integrated
        ? Icons.check
        : Icons.extension_off;
    final color = !installed
        ? AppColors.warning
        : integrated
        ? AppColors.success
        : AppColors.textSecondary;
    final status = !installed
        ? '(Requiere instalar software)'
        : integrated
        ? 'Instalado'
        : 'Instalado · integración pendiente';
    final detail = !installed
        ? tool.installHint
        : integrated
        ? tool.tool.description
        : 'Disponible en una integración posterior';

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(icon, size: 16, color: color),
              const SizedBox(width: DdSpacing.xs),
              Expanded(
                child: DdText(
                  tool.tool.label,
                  variant: DdTextVariant.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: DdSpacing.xs),
              Expanded(
                child: DdText(
                  status,
                  variant: DdTextVariant.caption,
                  color: color,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.end,
                ),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(left: 24),
            child: DdText(
              detail,
              variant: DdTextVariant.caption,
              color: !installed ? AppColors.warning : AppColors.textSecondary,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}

class _AuditToolRow extends StatelessWidget {
  const _AuditToolRow({
    required this.tool,
    required this.enabled,
    required this.installing,
    required this.onInstall,
  });

  final AuditToolStatus tool;
  final bool enabled;
  final bool installing;
  final VoidCallback onInstall;

  @override
  Widget build(BuildContext context) {
    final installed = tool.installed;
    final color = installing
        ? AppColors.info
        : installed
        ? AppColors.success
        : AppColors.warning;
    final status = installing
        ? 'Descargando…'
        : installed
        ? (tool.version ?? 'Instalado')
        : 'No instalado';
    final detail = installed ? tool.id.description : tool.id.installHint;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                installing
                    ? Icons.downloading
                    : installed
                    ? Icons.check
                    : Icons.warning_amber,
                size: 16,
                color: color,
              ),
              const SizedBox(width: DdSpacing.xs),
              Expanded(
                flex: 3,
                child: DdText(
                  tool.id.label,
                  variant: DdTextVariant.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: DdSpacing.xs),
              Expanded(
                flex: 2,
                child: DdText(
                  status,
                  variant: DdTextVariant.caption,
                  color: installing
                      ? AppColors.info
                      : installed
                      ? AppColors.textSecondary
                      : color,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.end,
                ),
              ),
              if (tool.isMissing) ...[
                const SizedBox(width: DdSpacing.xs),
                Semantics(
                  button: true,
                  label: installing
                      ? 'Descargando ${tool.id.label}'
                      : 'Descargar ${tool.id.label}',
                  child: DdIconButton(
                    key: ValueKey<String>('audit-download-${tool.id.name}'),
                    icon: installing ? Icons.hourglass_top : Icons.download,
                    size: 40,
                    onPressed: enabled && !installing ? onInstall : null,
                  ),
                ),
              ],
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(left: 24),
            child: DdText(
              detail,
              variant: DdTextVariant.caption,
              color: installed ? AppColors.textSecondary : color,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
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
              tool.installed ? (tool.version ?? 'Instalado') : 'No instalado',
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
