import 'package:flutter/material.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_icon_button.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_host.dart';

/// Fila compacta y de solo lectura de un host.
///
/// El botón `i` abre el detalle con IPv6, hostname, alias, vendor, fechas y
/// metadatos. La fila no selecciona objetivos porque la UI actual solo muestra
/// hosts.
final class HostRow extends StatelessWidget {
  const HostRow({super.key, required this.host, this.onDetails});

  final BettercapHost host;
  final VoidCallback? onDetails;

  @override
  Widget build(BuildContext context) {
    final name = _name(host);

    return Semantics(
      key: ValueKey<String>('bettercap-host-row-${host.mac}'),
      label: '${host.displayName}, ${host.ipv4 ?? 'sin IPv4'}',
      child: Material(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          constraints: const BoxConstraints(minHeight: 40),
          padding: const EdgeInsets.symmetric(horizontal: DdSpacing.xs),
          child: Row(
            children: [
              SizedBox(
                width: 116,
                child: DdText(
                  host.ipv4 ?? 'Sin IPv4',
                  variant: DdTextVariant.mono,
                  color: host.ipv4 == null ? AppColors.textSecondary : null,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: DdSpacing.xs),
              Expanded(
                child: DdText(
                  name,
                  variant: DdTextVariant.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: DdSpacing.xs),
              SizedBox(
                width: 120,
                child: DdText(
                  host.mac,
                  variant: DdTextVariant.caption,
                  color: AppColors.textSecondary,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (onDetails != null)
                DdIconButton(
                  key: ValueKey<String>('bettercap-host-detail-${host.mac}'),
                  icon: Icons.info_outline,
                  size: 36,
                  onPressed: onDetails,
                ),
            ],
          ),
        ),
      ),
    );
  }

  String _name(BettercapHost host) {
    final hostname = host.hostname?.trim();
    if (hostname != null && hostname.isNotEmpty) return hostname;
    final alias = host.alias?.trim();
    if (alias != null && alias.isNotEmpty) return alias;
    return '—';
  }
}
