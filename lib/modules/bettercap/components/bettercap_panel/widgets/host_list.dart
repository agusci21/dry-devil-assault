import 'package:flutter/material.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_divider.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';
import 'package:dry_devil/modules/bettercap/components/bettercap_panel/widgets/host_row.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_host.dart';

/// Lista completa de hosts dentro de [DdScrollArea].
///
/// No usa `ListView`: el módulo limita la cantidad de hosts y una `Column`
/// mantiene el coste de layout bajo en la Pi Zero 2 W.
final class HostList extends StatelessWidget {
  const HostList({
    super.key,
    required this.hosts,
    this.onDetails,
    this.emptyTitle = 'Sin hosts todavía',
    this.emptySubtitle = 'Inicia el motor y pulsa Descubrir',
  });

  final List<BettercapHost> hosts;
  final ValueChanged<BettercapHost>? onDetails;
  final String emptyTitle;
  final String emptySubtitle;

  @override
  Widget build(BuildContext context) {
    if (hosts.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: DdSpacing.sm),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            DdText(emptyTitle, variant: DdTextVariant.body),
            const SizedBox(height: DdSpacing.xs),
            DdText(
              emptySubtitle,
              variant: DdTextVariant.caption,
              color: AppColors.textSecondary,
            ),
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var index = 0; index < hosts.length; index++) ...[
          if (index > 0) const DdDivider(),
          HostRow(
            host: hosts[index],
            onDetails: onDetails == null
                ? null
                : () => onDetails!(hosts[index]),
          ),
        ],
      ],
    );
  }
}
