import 'package:flutter/material.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_expansion_panel.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';
import 'package:dry_devil/modules/vulnerabilities/entities/vuln_web_page.dart';

/// Páginas y servicios web locales descubiertos durante la detección.
final class VulnWebPageList extends StatelessWidget {
  const VulnWebPageList({
    super.key,
    required this.pages,
    this.maxVisible = 100,
  });

  final List<VulnWebPage> pages;
  final int maxVisible;

  @override
  Widget build(BuildContext context) {
    if (pages.isEmpty) return const SizedBox.shrink();
    final visible = pages.take(maxVisible).toList(growable: false);
    return DdExpansionPanel(
      title: 'Páginas web',
      subtitle: '${pages.length} servicio(s) HTTP/HTTPS',
      icon: Icons.public,
      initiallyExpanded: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const DdText(
            'Servidores web detectados en la red local. Un mismo host puede '
            'tener varios puertos y esquemas.',
            variant: DdTextVariant.caption,
            color: AppColors.textSecondary,
          ),
          const SizedBox(height: DdSpacing.sm),
          for (var index = 0; index < visible.length; index++) ...[
            _WebPageRow(page: visible[index]),
            if (index != visible.length - 1)
              const SizedBox(height: DdSpacing.xs),
          ],
          if (pages.length > visible.length) ...[
            const SizedBox(height: DdSpacing.xs),
            DdText(
              'Mostrando ${visible.length} de ${pages.length}.',
              variant: DdTextVariant.caption,
              color: AppColors.warning,
            ),
          ],
        ],
      ),
    );
  }
}

class _WebPageRow extends StatelessWidget {
  const _WebPageRow({required this.page});

  final VulnWebPage page;

  @override
  Widget build(BuildContext context) {
    final server = page.server?.trim();
    final title = page.title?.trim();
    final status = page.statusCode == null ? '' : 'HTTP ${page.statusCode}';
    final detail = <String>[
      if (status.isNotEmpty) status,
      if (server != null && server.isNotEmpty) server,
      if (title != null && title.isNotEmpty) title,
      'vía ${page.source}',
    ].join(' · ');

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: DdSpacing.sm,
        vertical: DdSpacing.xs,
      ),
      decoration: BoxDecoration(
        color: AppColors.surfaceAlt,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            page.scheme == 'https' ? Icons.lock_outline : Icons.language,
            color: AppColors.primary,
            size: 20,
          ),
          const SizedBox(width: DdSpacing.xs),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                DdText(
                  page.url,
                  variant: DdTextVariant.mono,
                  color: AppColors.textPrimary,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                DdText(
                  detail,
                  variant: DdTextVariant.caption,
                  color: AppColors.textSecondary,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
