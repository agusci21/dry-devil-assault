import 'package:flutter/material.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/formatters/format.dart';
import 'package:dry_devil/core/widgets/dd_icon_button.dart';
import 'package:dry_devil/core/widgets/dd_info_row.dart';
import 'package:dry_devil/core/widgets/dd_scroll_area.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_constants.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_host.dart';

/// Detalle completo, de solo lectura, de un host descubierto.
///
/// Reemplaza a la lista en la misma superficie. Muestra todos los campos que
/// expone Bettercap y acota la meta a [BettercapConstants.maxMeta] entradas.
final class BettercapHostDetailView extends StatelessWidget {
  const BettercapHostDetailView({
    super.key,
    required this.host,
    required this.onBack,
  });

  final BettercapHost host;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: ValueKey<String>('bettercap-host-detail-${host.mac}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              DdIconButton(
                key: const ValueKey<String>('bettercap-host-detail-back'),
                icon: Icons.arrow_back,
                size: 40,
                onPressed: onBack,
              ),
              const SizedBox(width: DdSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    DdText(
                      host.displayName,
                      variant: DdTextVariant.heading,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    DdText(
                      host.ipv4 ?? host.mac,
                      variant: DdTextVariant.caption,
                      color: AppColors.textSecondary,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: DdSpacing.sm),
          Expanded(
            child: DdScrollArea(
              buttonSize: 40,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  DdInfoRow(label: 'IP', value: host.ipv4 ?? '—', mono: true),
                  DdInfoRow(label: 'IPv6', value: host.ipv6 ?? '—', mono: true),
                  DdInfoRow(label: 'MAC', value: host.mac, mono: true),
                  DdInfoRow(label: 'Hostname', value: host.hostname ?? '—'),
                  DdInfoRow(label: 'Alias', value: host.alias ?? '—'),
                  DdInfoRow(label: 'Fabricante', value: host.vendor ?? '—'),
                  DdInfoRow(
                    label: 'Visto por primera vez',
                    value: Format.dateTime(host.firstSeen),
                  ),
                  DdInfoRow(
                    label: 'Visto por última vez',
                    value: Format.dateTime(host.lastSeen),
                  ),
                  if (host.meta.isNotEmpty) ...[
                    const SizedBox(height: DdSpacing.sm),
                    DdText(
                      'Meta (${_metaShown(host)})',
                      variant: DdTextVariant.heading,
                    ),
                    const SizedBox(height: DdSpacing.xs),
                    for (final entry in host.meta.entries.take(
                      BettercapConstants.maxMeta,
                    ))
                      DdInfoRow(
                        label: entry.key,
                        value: entry.value.isEmpty ? '—' : entry.value,
                        mono: true,
                      ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  int _metaShown(BettercapHost host) {
    final count = host.meta.length;
    return count > BettercapConstants.maxMeta
        ? BettercapConstants.maxMeta
        : count;
  }
}
