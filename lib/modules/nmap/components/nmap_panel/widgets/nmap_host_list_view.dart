import 'package:flutter/material.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_scroll_area.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';
import 'package:dry_devil/modules/nmap/components/nmap_panel/widgets/nmap_os_badge.dart';
import 'package:dry_devil/modules/nmap/entities/nmap_host.dart';

/// Zenmap-style list of discovered hosts, navigated with the scroll buttons.
final class NmapHostListView extends StatelessWidget {
  const NmapHostListView({
    super.key,
    required this.report,
    required this.onSelected,
    this.showSummary = true,
    this.selectedIndex,
  });

  final NmapScanReport report;
  final ValueChanged<int> onSelected;
  final bool showSummary;
  final int? selectedIndex;

  @override
  Widget build(BuildContext context) {
    final hosts = report.visibleHosts;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (showSummary) ...[
          Row(
            children: [
              Expanded(
                child: DdText(
                  '${hosts.length} ${hosts.length == 1 ? 'host' : 'hosts'}',
                  variant: DdTextVariant.body,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              DdText(
                '${report.openPortCount} puertos abiertos',
                variant: DdTextVariant.caption,
                color: AppColors.textSecondary,
              ),
            ],
          ),
          const SizedBox(height: DdSpacing.sm),
        ],
        Expanded(
          child: DdScrollArea(
            buttonSize: 40,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var index = 0; index < hosts.length; index++) ...[
                  _HostTile(
                    host: hosts[index],
                    selected: selectedIndex == index,
                    onTap: () => onSelected(index),
                  ),
                  if (index < hosts.length - 1)
                    const SizedBox(height: DdSpacing.sm),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _HostTile extends StatelessWidget {
  const _HostTile({
    required this.host,
    required this.selected,
    required this.onTap,
  });

  final NmapHost host;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final open = host.openPorts;
    final vulnerabilities = host.vulnerabilities;
    final subtitle = <String>[
      _statusLabel(host.status),
      if (open.isEmpty) 'sin puertos abiertos' else '${open.length} abiertos',
    ].join(' · ');

    return Semantics(
      button: true,
      selected: selected,
      label: 'Ver detalles de ${host.displayName} (${host.address})',
      child: Material(
        color: selected ? AppColors.surfaceAlt : AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Container(
            constraints: const BoxConstraints(minHeight: 56),
            padding: const EdgeInsets.all(DdSpacing.sm + DdSpacing.xs),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: selected ? AppColors.primary : AppColors.border,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: _statusColor(host.status),
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: DdSpacing.sm),
                    Expanded(
                      child: DdText(
                        host.displayName,
                        variant: DdTextVariant.body,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (vulnerabilities.isNotEmpty) ...[
                      Semantics(
                        label:
                            '${vulnerabilities.length} vulnerabilidades detectadas',
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.warning_amber,
                              color: AppColors.danger,
                              size: 16,
                            ),
                            const SizedBox(width: 2),
                            DdText(
                              '${vulnerabilities.length}',
                              variant: DdTextVariant.caption,
                              color: AppColors.danger,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: DdSpacing.xs),
                    ],
                    if (open.isNotEmpty)
                      DdText(
                        '${open.length} abiertos',
                        variant: DdTextVariant.label,
                        color: AppColors.primary,
                      ),
                  ],
                ),
                if (host.hostnames.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: DdText(
                      host.address,
                      variant: DdTextVariant.caption,
                      color: AppColors.textSecondary,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                if (host.bestOs != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: NmapOsBadge(
                      host: host,
                      compact: true,
                      showWhenUnknown: false,
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: DdText(
                    subtitle,
                    variant: DdTextVariant.caption,
                    color: AppColors.textSecondary,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (open.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: DdText(
                      _portSummary(open),
                      variant: DdTextVariant.mono,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _portSummary(List<NmapPort> ports) {
    const limit = 8;
    final labels = ports.take(limit).map((port) => port.label).join(', ');
    return ports.length > limit ? '$labels…' : labels;
  }

  String _statusLabel(NmapHostStatus status) {
    return switch (status) {
      NmapHostStatus.up => 'Activo',
      NmapHostStatus.down => 'Caído',
      NmapHostStatus.unknown => 'Desconocido',
    };
  }

  Color _statusColor(NmapHostStatus status) {
    return switch (status) {
      NmapHostStatus.up => AppColors.success,
      NmapHostStatus.down => AppColors.danger,
      NmapHostStatus.unknown => AppColors.textSecondary,
    };
  }
}
