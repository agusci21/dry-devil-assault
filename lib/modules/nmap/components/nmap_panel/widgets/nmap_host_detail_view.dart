import 'package:flutter/material.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/formatters/format.dart';
import 'package:dry_devil/core/widgets/dd_divider.dart';
import 'package:dry_devil/core/widgets/dd_icon_button.dart';
import 'package:dry_devil/core/widgets/dd_info_row.dart';
import 'package:dry_devil/core/widgets/dd_panel.dart';
import 'package:dry_devil/core/widgets/dd_scroll_area.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';
import 'package:dry_devil/modules/nmap/entities/nmap_host.dart';

/// Detailed characteristics of one discovered host.
final class NmapHostDetailView extends StatelessWidget {
  const NmapHostDetailView({
    super.key,
    required this.host,
    required this.index,
    required this.total,
    required this.onBack,
    required this.onPrevious,
    required this.onNext,
    this.showBackButton = true,
  });

  final NmapHost host;
  final int index;
  final int total;
  final VoidCallback onBack;
  final VoidCallback onPrevious;
  final VoidCallback onNext;
  final bool showBackButton;

  static const int _maxRenderedPorts = 300;
  static const int _maxRenderedHops = 30;

  @override
  Widget build(BuildContext context) {
    final renderedPorts = host.ports.take(_maxRenderedPorts).toList();
    final renderedHops = host.trace.take(_maxRenderedHops).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            if (showBackButton) ...[
              DdIconButton(icon: Icons.arrow_back, size: 40, onPressed: onBack),
              const SizedBox(width: DdSpacing.sm),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  DdText(
                    host.address,
                    variant: DdTextVariant.body,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (host.hostnames.isNotEmpty)
                    DdText(
                      host.displayName,
                      variant: DdTextVariant.caption,
                      color: AppColors.textSecondary,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                ],
              ),
            ),
            DdText(
              '${index + 1}/$total',
              variant: DdTextVariant.caption,
              color: AppColors.textSecondary,
            ),
            const SizedBox(width: DdSpacing.sm),
            DdIconButton(
              icon: Icons.chevron_left,
              size: 40,
              onPressed: onPrevious,
            ),
            const SizedBox(width: DdSpacing.xs),
            DdIconButton(
              icon: Icons.chevron_right,
              size: 40,
              onPressed: onNext,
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
                _summary(),
                const SizedBox(height: DdSpacing.sm),
                _ports(renderedPorts),
                if (host.osMatches.isNotEmpty) ...[
                  const SizedBox(height: DdSpacing.sm),
                  _operatingSystems(),
                ],
                if (host.scripts.isNotEmpty) ...[
                  const SizedBox(height: DdSpacing.sm),
                  _scripts(),
                ],
                if (renderedHops.isNotEmpty) ...[
                  const SizedBox(height: DdSpacing.sm),
                  _traceroute(renderedHops),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _summary() {
    final mac = host.macAddress;
    final networkAddresses = host.addresses
        .where((address) => address.type != 'mac')
        .toList(growable: false);
    final bestClass = host.bestOs?.classes.isEmpty ?? true
        ? null
        : host.bestOs!.classes.first;
    return DdPanel(
      title: 'Resumen',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          DdInfoRow(label: 'Estado', value: _statusLabel(host.status)),
          if (host.reason != null)
            DdInfoRow(label: 'Motivo', value: host.reason!),
          if (networkAddresses.length > 1)
            for (final address in networkAddresses)
              DdInfoRow(
                label: address.type.toUpperCase(),
                value: address.address,
                mono: true,
              )
          else
            DdInfoRow(label: 'Dirección', value: host.address, mono: true),
          DdInfoRow(
            label: 'Hostnames',
            value: host.hostnames.isEmpty ? '—' : host.hostnames.join(', '),
          ),
          if (mac != null)
            DdInfoRow(
              label: 'MAC',
              value: mac.vendor == null
                  ? mac.address
                  : '${mac.address} (${mac.vendor})',
              mono: true,
            ),
          DdInfoRow(label: 'SO', value: host.osLabel ?? 'No detectado'),
          if (bestClass != null)
            DdInfoRow(label: 'Clase SO', value: bestClass.label),
          if (host.uptimeSeconds != null)
            DdInfoRow(
              label: 'Encendido',
              value: Format.uptime(host.uptimeSeconds!),
            ),
          if (host.distance != null)
            DdInfoRow(label: 'Distancia', value: '${host.distance} saltos'),
          if (host.latencyMs != null)
            DdInfoRow(
              label: 'Latencia',
              value: '${host.latencyMs!.toStringAsFixed(1)} ms',
            ),
        ],
      ),
    );
  }

  Widget _ports(List<NmapPort> ports) {
    return DdPanel(
      title: 'Puertos (${host.ports.length})',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (ports.isEmpty)
            const DdText(
              'Sin puertos reportados.',
              variant: DdTextVariant.body,
              color: AppColors.textSecondary,
            )
          else
            for (var index = 0; index < ports.length; index++) ...[
              if (index > 0) const DdDivider(),
              _PortEntry(port: ports[index]),
            ],
          if (host.ports.length > _maxRenderedPorts)
            Padding(
              padding: const EdgeInsets.only(top: DdSpacing.sm),
              child: DdText(
                '… y ${host.ports.length - _maxRenderedPorts} puertos más.',
                variant: DdTextVariant.caption,
                color: AppColors.warning,
              ),
            ),
          if (host.extraPorts.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: DdSpacing.sm),
              child: DdText(
                host.extraPorts
                    .map(
                      (extra) =>
                          '${extra.count} ${extra.state}'
                          '${extra.protocol == null ? '' : '/${extra.protocol}'}',
                    )
                    .join(' · '),
                variant: DdTextVariant.caption,
                color: AppColors.textSecondary,
              ),
            ),
        ],
      ),
    );
  }

  Widget _operatingSystems() {
    return DdPanel(
      title: 'Sistema operativo',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final match in host.osMatches) ...[
            DdText(
              '${match.name} · ${match.accuracy}%',
              variant: DdTextVariant.label,
            ),
            for (final osClass in match.classes)
              Padding(
                padding: const EdgeInsets.only(left: DdSpacing.sm, top: 2),
                child: DdText(
                  osClass.label,
                  variant: DdTextVariant.caption,
                  color: AppColors.textSecondary,
                ),
              ),
            for (final cpe in match.classes.expand((item) => item.cpes))
              Padding(
                padding: const EdgeInsets.only(left: DdSpacing.sm),
                child: DdText(
                  cpe,
                  variant: DdTextVariant.mono,
                  color: AppColors.textSecondary,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            const SizedBox(height: DdSpacing.sm),
          ],
        ],
      ),
    );
  }

  Widget _scripts() {
    return DdPanel(
      title: 'Scripts NSE',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var index = 0; index < host.scripts.length; index++) ...[
            if (index > 0) const DdDivider(),
            _ScriptEntry(script: host.scripts[index]),
          ],
        ],
      ),
    );
  }

  Widget _traceroute(List<NmapHop> hops) {
    return DdPanel(
      title: 'Ruta',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final hop in hops)
            DdText(
              '${hop.ttl}  ${hop.address}'
              '${hop.host == null ? '' : ' (${hop.host})'}'
              '${hop.rtt == null ? '' : '  ${hop.rtt!.toStringAsFixed(1)} ms'}',
              variant: DdTextVariant.mono,
            ),
          if (host.trace.length > _maxRenderedHops)
            Padding(
              padding: const EdgeInsets.only(top: DdSpacing.sm),
              child: DdText(
                '… y ${host.trace.length - _maxRenderedHops} saltos más.',
                variant: DdTextVariant.caption,
                color: AppColors.warning,
              ),
            ),
        ],
      ),
    );
  }

  String _statusLabel(NmapHostStatus status) {
    return switch (status) {
      NmapHostStatus.up => 'Activo',
      NmapHostStatus.down => 'Caído',
      NmapHostStatus.unknown => 'Desconocido',
    };
  }
}

class _PortEntry extends StatelessWidget {
  const _PortEntry({required this.port});

  final NmapPort port;

  @override
  Widget build(BuildContext context) {
    final stateColor = switch (port.state) {
      'open' => AppColors.success,
      'filtered' => AppColors.warning,
      _ => AppColors.textSecondary,
    };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: DdSpacing.xs),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              DdText(
                port.label,
                variant: DdTextVariant.mono,
                color: AppColors.primary,
              ),
              const SizedBox(width: DdSpacing.sm),
              DdText(
                port.state,
                variant: DdTextVariant.label,
                color: stateColor,
              ),
              if (port.reason != null) ...[
                const SizedBox(width: DdSpacing.sm),
                Expanded(
                  child: DdText(
                    port.reason!,
                    variant: DdTextVariant.caption,
                    color: AppColors.textSecondary,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ],
          ),
          DdText(port.serviceLabel, variant: DdTextVariant.caption),
          for (final cpe in port.cpes)
            DdText(
              cpe,
              variant: DdTextVariant.mono,
              color: AppColors.textSecondary,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          for (final script in port.scripts)
            Padding(
              padding: const EdgeInsets.only(top: DdSpacing.xs),
              child: _ScriptEntry(script: script),
            ),
        ],
      ),
    );
  }
}

class _ScriptEntry extends StatelessWidget {
  const _ScriptEntry({required this.script});

  final NmapScript script;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        DdText(script.id, variant: DdTextVariant.label, color: AppColors.info),
        if (script.output.isNotEmpty)
          DdText(
            script.output,
            variant: DdTextVariant.mono,
            color: AppColors.textSecondary,
          ),
      ],
    );
  }
}
