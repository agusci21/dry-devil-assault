import 'package:flutter/material.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';
import 'package:dry_devil/modules/nmap/entities/nmap_host.dart';

/// Representative Material icon for an OS family.
IconData nmapOsIcon(NmapOsFamily family) {
  return switch (family) {
    NmapOsFamily.windows => Icons.window,
    NmapOsFamily.linux => Icons.terminal,
    NmapOsFamily.macos => Icons.apple,
    NmapOsFamily.android => Icons.android,
    NmapOsFamily.ios => Icons.phone_iphone,
    NmapOsFamily.unix => Icons.developer_board,
    NmapOsFamily.networkDevice => Icons.router,
    NmapOsFamily.printer => Icons.print,
    NmapOsFamily.embedded => Icons.memory,
    NmapOsFamily.unknown => Icons.devices_other,
  };
}

/// Operating-system guess with icon, name and version.
///
/// Nmap reports probabilities rather than certainties, so the accuracy is
/// shown as a percentage when available.
final class NmapOsBadge extends StatelessWidget {
  const NmapOsBadge({
    super.key,
    required this.host,
    this.compact = false,
    this.showWhenUnknown = true,
  });

  final NmapHost host;
  final bool compact;
  final bool showWhenUnknown;

  @override
  Widget build(BuildContext context) {
    final match = host.bestOs;
    if (match == null && !showWhenUnknown) return const SizedBox.shrink();

    final family = host.osFamily;
    final iconSize = compact ? 16.0 : 24.0;
    final boxSize = compact ? 26.0 : 40.0;
    final version = match?.versionLabel;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: boxSize,
          height: boxSize,
          decoration: BoxDecoration(
            color: AppColors.surfaceAlt,
            borderRadius: BorderRadius.circular(compact ? 6 : 10),
            border: Border.all(color: AppColors.border),
          ),
          child: Icon(
            nmapOsIcon(family),
            size: iconSize,
            color: family == NmapOsFamily.unknown
                ? AppColors.textSecondary
                : AppColors.primary,
          ),
        ),
        SizedBox(width: compact ? DdSpacing.xs : DdSpacing.sm),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              DdText(
                match?.name ?? 'SO no detectado',
                variant: compact ? DdTextVariant.caption : DdTextVariant.label,
                maxLines: compact ? 1 : 2,
                overflow: TextOverflow.ellipsis,
              ),
              if (match != null && version != null)
                DdText(
                  'Versión $version',
                  variant: DdTextVariant.caption,
                  color: AppColors.textSecondary,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              if (match != null && !compact && match.accuracy > 0)
                DdText(
                  '${match.accuracy}% de coincidencia',
                  variant: DdTextVariant.caption,
                  color: AppColors.textSecondary,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
            ],
          ),
        ),
      ],
    );
  }
}
