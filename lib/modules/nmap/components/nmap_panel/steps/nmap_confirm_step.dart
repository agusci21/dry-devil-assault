import 'package:flutter/material.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_button.dart';
import 'package:dry_devil/core/widgets/dd_expansion_panel.dart';
import 'package:dry_devil/core/widgets/dd_panel.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';
import 'package:dry_devil/modules/nmap/components/nmap_panel/cubit/nmap_state.dart';
import 'package:dry_devil/modules/nmap/components/nmap_panel/widgets/nmap_command_preview.dart';
import 'package:dry_devil/modules/nmap/entities/nmap_scan_config.dart';

/// Step 5: colored command preview, explanation and execution.
final class NmapConfirmStep extends StatelessWidget {
  const NmapConfirmStep({
    super.key,
    required this.state,
    required this.onStepTap,
    required this.onExecute,
  });

  final NmapState state;
  final ValueChanged<NmapStep> onStepTap;
  final VoidCallback onExecute;

  @override
  Widget build(BuildContext context) {
    final command = state.command;
    if (command == null) {
      return DdPanel(
        child: DdText(
          'Completa la configuración para ver el comando.',
          variant: DdTextVariant.body,
          color: AppColors.textSecondary,
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!state.isRoot) ...[
          DdPanel(
            padding: const EdgeInsets.all(DdSpacing.sm + DdSpacing.xs),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(
                  Icons.admin_panel_settings_outlined,
                  color: AppColors.warning,
                  size: 22,
                ),
                const SizedBox(width: DdSpacing.sm),
                Expanded(
                  child: DdText(
                    'La app no corre como root: se usará sudo -n. Si sudo pide '
                    'contraseña, el escaneo fallará. En la Raspberry Pi la app '
                    'ya se ejecuta como root.',
                    variant: DdTextVariant.caption,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: DdSpacing.sm),
        ],
        DdExpansionPanel(
          title: 'Comando a ejecutar',
          subtitle: state.isRoot ? 'Como root' : 'Con sudo -n',
          icon: Icons.terminal,
          initiallyExpanded: true,
          child: NmapCommandPreview(command: command, onStepTap: onStepTap),
        ),
        const SizedBox(height: DdSpacing.md),
        DdButton(
          label: state.privilegeKnown
              ? 'Ejecutar escaneo'
              : 'Comprobando privilegios…',
          icon: Icons.play_arrow,
          onPressed: state.canExecute ? onExecute : null,
        ),
        const SizedBox(height: DdSpacing.sm),
        DdExpansionPanel(
          title: 'Resumen',
          icon: Icons.summarize_outlined,
          initiallyExpanded: false,
          child: DdText(
            command.summary,
            variant: DdTextVariant.body,
            color: AppColors.textSecondary,
          ),
        ),
        const SizedBox(height: DdSpacing.sm),
        DdExpansionPanel(
          title: 'Explicación del comando',
          subtitle: '${command.segments.length} fragmentos',
          icon: Icons.menu_book_outlined,
          initiallyExpanded: false,
          child: NmapCommandExplanation(command: command, onStepTap: onStepTap),
        ),
      ],
    );
  }
}
