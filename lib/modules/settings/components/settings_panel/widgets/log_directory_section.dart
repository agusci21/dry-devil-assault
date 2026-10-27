import 'package:flutter/material.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_button.dart';
import 'package:dry_devil/core/widgets/dd_expansion_panel.dart';
import 'package:dry_devil/core/widgets/dd_info_row.dart';
import 'package:dry_devil/core/widgets/dd_status_indicator.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';
import 'package:dry_devil/modules/settings/entities/directory_entry.dart';

/// Log directory section: shows the configured directory and a fully touch
/// navigable directory picker.
///
/// The subdirectory list is a plain [Column] (not a scroll view): the panel's
/// outer `DdScrollArea` owns the scrolling.
final class LogDirectorySection extends StatelessWidget {
  const LogDirectorySection({
    super.key,
    required this.configuredDirectory,
    required this.browsePath,
    required this.writable,
    required this.directories,
    required this.hasCustomDirectory,
    required this.onReset,
    required this.onUp,
    required this.onSelect,
    required this.onOpen,
  });

  final String configuredDirectory;
  final String browsePath;
  final bool writable;
  final List<DirectoryEntry> directories;
  final bool hasCustomDirectory;
  final VoidCallback onReset;
  final VoidCallback onUp;
  final VoidCallback onSelect;
  final ValueChanged<DirectoryEntry> onOpen;

  @override
  Widget build(BuildContext context) {
    return DdExpansionPanel(
      title: 'Directorio de logs',
      subtitle: configuredDirectory,
      icon: Icons.folder,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          DdInfoRow(
            label: 'Configurado',
            value: configuredDirectory,
            mono: true,
          ),
          const SizedBox(height: DdSpacing.sm),
          DdButton(
            key: const Key('settings-log-reset'),
            label: 'Usar predeterminado',
            icon: Icons.restore,
            onPressed: hasCustomDirectory ? onReset : null,
          ),
          const SizedBox(height: DdSpacing.sm),
          DdInfoRow(label: 'Carpeta', value: browsePath, mono: true),
          const SizedBox(height: DdSpacing.xs),
          DdStatusIndicator(
            color: writable ? AppColors.success : AppColors.danger,
            label: writable ? 'Escribible' : 'No escribible',
          ),
          const SizedBox(height: DdSpacing.sm),
          Row(
            children: [
              Expanded(
                child: DdButton(
                  key: const Key('settings-dir-up'),
                  label: 'Subir',
                  icon: Icons.arrow_upward,
                  onPressed: browsePath == '/' ? null : onUp,
                ),
              ),
              const SizedBox(width: DdSpacing.sm),
              Expanded(
                flex: 2,
                child: DdButton(
                  key: const Key('settings-dir-select'),
                  label: 'Seleccionar esta carpeta',
                  icon: Icons.check,
                  onPressed: writable ? onSelect : null,
                ),
              ),
            ],
          ),
          const SizedBox(height: DdSpacing.sm),
          const DdText('Subcarpetas', variant: DdTextVariant.label),
          const SizedBox(height: DdSpacing.xs),
          if (directories.isEmpty)
            const DdText('Sin subcarpetas', variant: DdTextVariant.caption)
          else
            for (final entry in directories)
              Padding(
                padding: const EdgeInsets.only(bottom: DdSpacing.xs),
                child: DdButton(
                  key: ValueKey('settings-dir-${entry.path}'),
                  label: entry.name,
                  icon: Icons.folder_open,
                  onPressed: () => onOpen(entry),
                ),
              ),
        ],
      ),
    );
  }
}
