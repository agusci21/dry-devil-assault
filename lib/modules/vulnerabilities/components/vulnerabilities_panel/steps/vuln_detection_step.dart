import 'package:flutter/material.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_alert.dart';
import 'package:dry_devil/core/widgets/dd_button.dart';
import 'package:dry_devil/core/widgets/dd_checkbox.dart';
import 'package:dry_devil/core/widgets/dd_expansion_panel.dart';
import 'package:dry_devil/core/widgets/dd_icon_button.dart';
import 'package:dry_devil/core/widgets/dd_info_row.dart';
import 'package:dry_devil/core/widgets/dd_panel.dart';
import 'package:dry_devil/core/widgets/dd_progress.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';
import 'package:dry_devil/core/widgets/dd_text_field.dart';
import 'package:dry_devil/modules/vulnerabilities/components/vulnerabilities_panel/cubit/vulnerabilities_state.dart';
import 'package:dry_devil/modules/vulnerabilities/components/vulnerabilities_panel/widgets/vuln_detection_pipeline.dart';
import 'package:dry_devil/modules/vulnerabilities/components/vulnerabilities_panel/widgets/vuln_finding_list.dart';
import 'package:dry_devil/modules/vulnerabilities/components/vulnerabilities_panel/widgets/vuln_target_selector.dart';
import 'package:dry_devil/modules/vulnerabilities/components/vulnerabilities_panel/widgets/vuln_tool_list.dart';
import 'package:dry_devil/modules/vulnerabilities/components/vulnerabilities_panel/widgets/vuln_web_page_list.dart';
import 'package:dry_devil/modules/vulnerabilities/entities/vuln_finding.dart';
import 'package:dry_devil/modules/vulnerabilities/entities/vuln_scan_profile.dart';
import 'package:dry_devil/modules/vulnerabilities/entities/vuln_target.dart';
import 'package:dry_devil/modules/vulnerabilities/entities/vuln_tool.dart';

/// Paso 1: objetivo, plan configurable de herramientas y hallazgos.
final class VulnDetectionStep extends StatefulWidget {
  const VulnDetectionStep({
    super.key,
    required this.state,
    required this.onToolToggled,
    required this.onMoveTool,
    required this.onScanPortsChanged,
    required this.onWebPortsChanged,
    required this.onProbeHttpsChanged,
    required this.onResetPlan,
    required this.onProfileSelected,
    required this.onTargetChanged,
    required this.onStart,
    required this.onCancel,
    required this.onFindingSelected,
    required this.onStepSelected,
  });

  final VulnerabilitiesState state;
  final ValueChanged<VulnDetectionTool> onToolToggled;
  final void Function(VulnDetectionTool tool, int delta) onMoveTool;
  final ValueChanged<String> onScanPortsChanged;
  final ValueChanged<String> onWebPortsChanged;
  final ValueChanged<bool> onProbeHttpsChanged;
  final VoidCallback onResetPlan;
  final ValueChanged<VulnScanProfile> onProfileSelected;
  final ValueChanged<VulnTarget> onTargetChanged;
  final VoidCallback onStart;
  final VoidCallback onCancel;
  final ValueChanged<VulnFinding> onFindingSelected;
  final ValueChanged<int> onStepSelected;

  @override
  State<VulnDetectionStep> createState() => _VulnDetectionStepState();
}

class _VulnDetectionStepState extends State<VulnDetectionStep> {
  String? _warning;

  String _portSummary(List<int> ports) {
    const limit = 24;
    final shown = ports.take(limit).join(', ');
    return ports.length > limit ? '$shown +${ports.length - limit}' : shown;
  }

  IconData _profileIcon(VulnScanProfile profile) {
    return switch (profile) {
      VulnScanProfile.quick => Icons.bolt,
      VulnScanProfile.web => Icons.public,
      VulnScanProfile.deep => Icons.manage_search,
      VulnScanProfile.openVas => Icons.hub_outlined,
    };
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final statuses = mergeVulnToolStatuses(
      detected: state.detectionTools,
      expected: {
        for (final tool in VulnDetectionTool.values) tool.name: tool.label,
      },
    );
    final plan = state.detectionPlan;
    final planIds = <String>{for (final tool in plan) tool.name};
    final unavailable = plan
        .where((tool) => !state.isToolAvailable(tool))
        .toList();
    final running =
        state.phase == VulnRunPhase.running ||
        state.phase == VulnRunPhase.finishing;
    final progress = state.progress;
    final canScan = state.canStartDetection;
    final seed = state.seed;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (state.message != null) ...[
          DdAlert(message: state.message!),
          const SizedBox(height: DdSpacing.sm),
        ],
        DdExpansionPanel(
          title: 'Objetivo',
          subtitle: state.target.toNmapText(),
          icon: Icons.my_location,
          initiallyExpanded: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              VulnTargetSelector(
                target: state.target,
                enabled: !running,
                onChanged: widget.onTargetChanged,
              ),
              if (seed != null) ...[
                const SizedBox(height: DdSpacing.sm),
                DdInfoRow(label: 'Origen', value: seed.originLabel),
                DdInfoRow(
                  label: 'Puertos Nmap',
                  value: seed.openTcpPorts.isEmpty
                      ? 'Sin puertos abiertos'
                      : _portSummary(seed.openTcpPorts),
                  mono: true,
                ),
                DdInfoRow(
                  label: 'Web Nmap',
                  value: seed.webPorts.isEmpty
                      ? 'Sin servicios web detectados'
                      : _portSummary(seed.webPorts),
                  mono: true,
                ),
                if (seed.probeHttps)
                  const DdInfoRow(
                    label: 'HTTPS',
                    value: 'Sí, se probará en los puertos web',
                  ),
                if (seed.findings.isNotEmpty)
                  DdInfoRow(
                    label: 'Hallazgos NSE',
                    value: '${seed.findings.length} ya conocidos',
                  ),
              ],
            ],
          ),
        ),
        const SizedBox(height: DdSpacing.sm),
        DdExpansionPanel(
          title: 'Perfil de auditoría',
          subtitle: state.profileLabel,
          icon: Icons.tune,
          initiallyExpanded: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const DdText(
                'El perfil rellena el plan; después podés ajustar herramientas '
                'y orden. OpenVAS no se incluye salvo que elijas su perfil.',
                variant: DdTextVariant.caption,
                color: AppColors.textSecondary,
              ),
              const SizedBox(height: DdSpacing.sm),
              for (final profile in VulnScanProfile.values) ...[
                DdButton(
                  label: profile.label,
                  icon: _profileIcon(profile),
                  selected: state.profile == profile,
                  dense: true,
                  onPressed: running
                      ? null
                      : () => widget.onProfileSelected(profile),
                ),
                if (profile != VulnScanProfile.values.last)
                  const SizedBox(height: DdSpacing.xs),
              ],
              const SizedBox(height: DdSpacing.xs),
              DdText(
                state.profile?.description ??
                    (state.deepScan
                        ? 'Plan personalizado con comandos profundos activos '
                              '(Nuclei todas las severidades y Nmap '
                              'vuln+vulners).'
                        : 'Plan personalizado: no coincide con un perfil.'),
                variant: DdTextVariant.caption,
                color: AppColors.textSecondary,
              ),
            ],
          ),
        ),
        const SizedBox(height: DdSpacing.sm),
        DdExpansionPanel(
          title: 'Plan de detección',
          subtitle: plan.isEmpty
              ? 'Sin herramientas'
              : '${plan.length} paso(s) · ${plan.first.shortLabel} → '
                    '${plan.last.shortLabel}',
          icon: Icons.route,
          initiallyExpanded: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const DdText(
                'Elegí las herramientas y el orden. Naabu descubre puertos; '
                'el sondeo web reporta Apache, Tomcat, nginx y otras páginas '
                'locales; Nuclei, Nikto y Wapiti buscan vulnerabilidades web. '
                'OpenVAS queda como último paso opcional. SQLMap y los ataques '
                'de inyección van en otro módulo.',
                variant: DdTextVariant.caption,
                color: AppColors.textSecondary,
              ),
              const SizedBox(height: DdSpacing.sm),
              DdTextField(
                label: 'Puertos a escanear',
                initialValue: state.scanPortsText,
                hint: '1-10000 o 80,443,8080',
                helper: 'Naabu y Nmap. Vacío = top 1000 de Naabu.',
                enabled: !running,
                onChanged: widget.onScanPortsChanged,
              ),
              const SizedBox(height: DdSpacing.xs),
              DdTextField(
                label: 'Puertos web',
                initialValue: state.webPortsText,
                hint: '80,443,8080,8082,8181',
                helper: 'Sondeo HTTP/HTTPS y objetivos de Nuclei/Nikto/Wapiti.',
                enabled: !running,
                onChanged: widget.onWebPortsChanged,
              ),
              const SizedBox(height: DdSpacing.xs),
              DdCheckbox(
                label: 'Probar también HTTPS',
                subtitle: 'Añade https:// a cada puerto web',
                value: state.probeHttps,
                onChanged: running ? null : widget.onProbeHttpsChanged,
              ),
              const SizedBox(height: DdSpacing.sm),
              const DdText(
                'Herramientas disponibles',
                variant: DdTextVariant.label,
                color: AppColors.textPrimary,
              ),
              const SizedBox(height: DdSpacing.xs),
              VulnToolList(
                statuses: statuses,
                selectedIds: planIds,
                onToggled: (status) {
                  final tool = VulnDetectionTool.values.asNameMap()[status.id];
                  if (tool == null) return;
                  setState(() => _warning = null);
                  widget.onToolToggled(tool);
                },
                onBlocked: (status) {
                  final detail = status.detail?.trim();
                  final suffix = detail == null || detail.isEmpty
                      ? ''
                      : ' $detail';
                  setState(() {
                    _warning =
                        '${status.label} se agregó al plan, pero no está '
                        'disponible.${suffix.isEmpty ? '' : suffix}';
                  });
                },
              ),
              if (_warning != null) ...[
                const SizedBox(height: DdSpacing.sm),
                DdAlert(message: _warning!),
              ],
              if (unavailable.isNotEmpty) ...[
                const SizedBox(height: DdSpacing.sm),
                DdAlert(
                  message:
                      'Estas herramientas no están disponibles y se omitirán: '
                      '${unavailable.map((tool) => tool.label).join(', ')}.',
                ),
              ],
              const SizedBox(height: DdSpacing.sm),
              if (plan.isNotEmpty) ...[
                const DdText(
                  'Orden de ejecución',
                  variant: DdTextVariant.label,
                  color: AppColors.textPrimary,
                ),
                const SizedBox(height: DdSpacing.xs),
                for (var index = 0; index < plan.length; index++)
                  _PlanRow(
                    index: index,
                    tool: plan[index],
                    first: index == 0,
                    last: index == plan.length - 1,
                    enabled: !running,
                    onMove: widget.onMoveTool,
                  ),
              ],
              const SizedBox(height: DdSpacing.sm),
              DdButton(
                label: 'Plan recomendado',
                icon: Icons.auto_awesome,
                dense: true,
                onPressed: running ? null : widget.onResetPlan,
              ),
            ],
          ),
        ),
        const SizedBox(height: DdSpacing.md),
        DdButton(
          key: const ValueKey<String>('vuln-scan-button'),
          label: 'Escanear plan',
          icon: Icons.play_arrow,
          onPressed: running ? null : (canScan ? widget.onStart : null),
        ),
        if (state.phase == VulnRunPhase.running) ...[
          const SizedBox(height: DdSpacing.sm),
          DdButton(
            key: const ValueKey<String>('vuln-scan-cancel'),
            label: 'Cancelar',
            icon: Icons.stop,
            danger: true,
            onPressed: widget.onCancel,
          ),
        ],
        if (state.phase == VulnRunPhase.running ||
            state.phase == VulnRunPhase.finishing) ...[
          const SizedBox(height: DdSpacing.sm),
          DdProgress(
            value: progress,
            label: state.phase == VulnRunPhase.finishing
                ? 'Procesando hallazgos…'
                : progress == null
                ? 'Detección en curso…'
                : 'Detección en curso · ${(progress * 100).round()}%',
          ),
        ],
        if (state.detectionSteps.isNotEmpty) ...[
          const SizedBox(height: DdSpacing.md),
          VulnDetectionPipeline(
            steps: state.detectionSteps,
            activeIndex: state.activeDetectionStepIndex,
            onSelected: widget.onStepSelected,
          ),
        ],
        if (state.openPorts.isNotEmpty) ...[
          const SizedBox(height: DdSpacing.sm),
          DdExpansionPanel(
            title: 'Puertos abiertos',
            subtitle: '${state.openPorts.length} puerto(s)',
            icon: Icons.lan_outlined,
            child: DdText(
              state.openPorts.length <= 200
                  ? state.openPorts.join(' · ')
                  : '${state.openPorts.take(200).join(' · ')} …',
              variant: DdTextVariant.mono,
              color: AppColors.textPrimary,
            ),
          ),
        ],
        if (state.webPages.isNotEmpty) ...[
          const SizedBox(height: DdSpacing.sm),
          VulnWebPageList(pages: state.webPages),
        ],
        if (state.discoveringExploits) ...[
          const SizedBox(height: DdSpacing.sm),
          const DdProgress(label: 'Buscando módulos compatibles…'),
        ],
        if (state.phase == VulnRunPhase.idle &&
            state.findings.isEmpty &&
            state.webPages.isEmpty &&
            state.detectionSteps.isEmpty) ...[
          const SizedBox(height: DdSpacing.sm),
          const DdPanel(
            child: DdText(
              'Configurá el objetivo y el plan; después pulsá Escanear plan. '
              'Al terminar, seleccioná un hallazgo y usá › en el encabezado '
              'para pasar a ejecución.',
              variant: DdTextVariant.caption,
              color: AppColors.textSecondary,
            ),
          ),
        ],
        if (!running && state.findings.isNotEmpty) ...[
          const SizedBox(height: DdSpacing.md),
          DdText(
            'Hallazgos',
            variant: DdTextVariant.heading,
            color: AppColors.textPrimary,
          ),
          const SizedBox(height: DdSpacing.xs),
          const DdText(
            'Tocá un hallazgo para seleccionarlo. Usá › en el encabezado para '
            'pasar a ejecución.',
            variant: DdTextVariant.caption,
            color: AppColors.textSecondary,
          ),
          const SizedBox(height: DdSpacing.sm),
          VulnFindingList(
            groups: state.findingsByHost,
            onSelected: widget.onFindingSelected,
            selectedFinding: state.selectedFinding,
          ),
        ],
        if (!running &&
            state.phase == VulnRunPhase.done &&
            state.findings.isEmpty &&
            state.webPages.isEmpty &&
            state.message == null) ...[
          const SizedBox(height: DdSpacing.sm),
          const DdPanel(
            child: DdText(
              'La detección no encontró hallazgos ni páginas web.',
              variant: DdTextVariant.body,
              color: AppColors.textSecondary,
            ),
          ),
        ],
        if (state.historySaved) ...[
          const SizedBox(height: DdSpacing.sm),
          const DdText(
            'Auditoría guardada en el historial.',
            variant: DdTextVariant.caption,
            color: AppColors.success,
          ),
        ],
      ],
    );
  }
}

class _PlanRow extends StatelessWidget {
  const _PlanRow({
    required this.index,
    required this.tool,
    required this.first,
    required this.last,
    required this.enabled,
    required this.onMove,
  });

  final int index;
  final VulnDetectionTool tool;
  final bool first;
  final bool last;
  final bool enabled;
  final void Function(VulnDetectionTool tool, int delta) onMove;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: DdText(
            '${index + 1}. ${tool.label}',
            variant: DdTextVariant.body,
            color: AppColors.textPrimary,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        DdIconButton(
          icon: Icons.arrow_upward,
          size: 36,
          onPressed: enabled && !first ? () => onMove(tool, -1) : null,
        ),
        DdIconButton(
          icon: Icons.arrow_downward,
          size: 36,
          onPressed: enabled && !last ? () => onMove(tool, 1) : null,
        ),
      ],
    );
  }
}
