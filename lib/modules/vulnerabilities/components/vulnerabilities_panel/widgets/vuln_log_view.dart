import 'package:flutter/material.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_expansion_panel.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';

/// Salida en vivo de la detección o explotación.
///
/// No abre un scroll propio: el paso completo ya vive dentro de un
/// `DdScrollArea`. Se conservan como máximo [maxLines] líneas.
final class VulnLogView extends StatelessWidget {
  const VulnLogView({
    super.key,
    required this.lines,
    this.maxLines = 200,
    this.initiallyExpanded = false,
  });

  final List<String> lines;
  final int maxLines;
  final bool initiallyExpanded;

  @override
  Widget build(BuildContext context) {
    final visible = lines.length > maxLines
        ? lines.sublist(lines.length - maxLines)
        : lines;
    final latest = visible.isEmpty ? 'Sin salida todavía' : visible.last;

    return DdExpansionPanel(
      title: 'Salida en vivo',
      subtitle: latest,
      icon: Icons.terminal,
      initiallyExpanded: initiallyExpanded,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DdText(
            '${visible.length} líneas · se conservan las últimas $maxLines.',
            variant: DdTextVariant.caption,
            color: AppColors.textSecondary,
          ),
          if (visible.isEmpty) ...[
            const SizedBox(height: DdSpacing.sm),
            const DdText(
              'Esperando salida del proceso…',
              variant: DdTextVariant.body,
              color: AppColors.textSecondary,
            ),
          ] else ...[
            const SizedBox(height: DdSpacing.sm),
            for (final line in visible)
              DdText(
                line.isEmpty ? ' ' : line,
                variant: DdTextVariant.mono,
                color: AppColors.textPrimary,
              ),
          ],
        ],
      ),
    );
  }
}
