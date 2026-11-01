import 'package:flutter/material.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_host.dart';

/// Fila compacta de un host, seleccionable cuando recibe [onTap].
///
/// El nombre (hostname o alias) es el título y la IPv4 el subtítulo. Si el host
/// no tiene nombre, la IPv4 pasa a ser el título. La MAC y el resto de datos no
/// se muestran en la lista. Sin [onTap] la fila es de solo lectura.
final class HostRow extends StatelessWidget {
  const HostRow({
    super.key,
    required this.host,
    this.selected = false,
    this.onTap,
  });

  final BettercapHost host;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final name = _name(host);
    final ipv4 = host.ipv4;
    final title = name ?? ipv4 ?? 'Sin IPv4';
    final subtitle = name == null ? null : (ipv4 ?? 'Sin IPv4');

    final semanticsLabel = [
      title,
      ?subtitle,
      if (onTap != null) selected ? 'seleccionado' : 'no seleccionado',
    ].join(', ');

    return Semantics(
      key: ValueKey<String>('bettercap-host-row-${host.mac}'),
      button: onTap != null,
      selected: onTap == null ? null : selected,
      label: semanticsLabel,
      child: Material(
        color: selected ? AppColors.surfaceAlt : AppColors.surface,
        borderRadius: BorderRadius.circular(8),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(8),
          child: Container(
            constraints: const BoxConstraints(minHeight: 48),
            padding: const EdgeInsets.symmetric(
              horizontal: DdSpacing.xs,
              vertical: DdSpacing.xs,
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      DdText(
                        title,
                        variant: name == null
                            ? DdTextVariant.mono
                            : DdTextVariant.label,
                        color: ipv4 == null && name == null
                            ? AppColors.textSecondary
                            : null,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (subtitle != null)
                        DdText(
                          subtitle,
                          variant: DdTextVariant.caption,
                          color: AppColors.textSecondary,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                    ],
                  ),
                ),
                if (onTap != null)
                  // Separa el indicador del borde derecho sin recortar el área
                  // táctil: el InkWell sigue cubriendo toda la fila.
                  Padding(
                    padding: const EdgeInsets.only(right: DdSpacing.md),
                    child: Icon(
                      selected
                          ? Icons.check_box
                          : Icons.check_box_outline_blank,
                      size: 24,
                      color: selected
                          ? AppColors.primary
                          : AppColors.textSecondary,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String? _name(BettercapHost host) {
    final hostname = host.hostname?.trim();
    if (hostname != null && hostname.isNotEmpty) return hostname;
    final alias = host.alias?.trim();
    if (alias != null && alias.isNotEmpty) return alias;
    return null;
  }
}
