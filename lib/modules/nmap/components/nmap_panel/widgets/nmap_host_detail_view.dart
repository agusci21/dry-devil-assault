import 'package:flutter/material.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/formatters/format.dart';
import 'package:dry_devil/core/widgets/dd_button.dart';
import 'package:dry_devil/core/widgets/dd_divider.dart';
import 'package:dry_devil/core/widgets/dd_expansion_panel.dart';
import 'package:dry_devil/core/widgets/dd_icon_button.dart';
import 'package:dry_devil/core/widgets/dd_info_row.dart';
import 'package:dry_devil/core/widgets/dd_scroll_area.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';
import 'package:dry_devil/modules/nmap/components/nmap_panel/widgets/nmap_os_badge.dart';
import 'package:dry_devil/modules/nmap/entities/nmap_host.dart';
import 'package:dry_devil/modules/nmap/entities/nmap_host_suggestion.dart';
import 'package:dry_devil/modules/nmap/entities/nmap_scan_config.dart';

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
    this.showHeader = true,
    this.onRescanHost,
    this.onRunSuggestion,
    this.onAuditVulnerabilities,
  });

  final NmapHost host;
  final int index;
  final int total;
  final VoidCallback onBack;
  final VoidCallback onPrevious;
  final VoidCallback onNext;
  final bool showBackButton;

  /// When false the app bar owns the host navigation, so this view only
  /// renders the content (no duplicated top bar).
  final bool showHeader;

  /// Opens the wizard on step 1 with this host's IP prefilled.
  final ValueChanged<NmapHost>? onRescanHost;

  /// Applies a follow-up suggestion (uses [NmapHostSuggestion.configFor]).
  final ValueChanged<NmapScanConfig>? onRunSuggestion;

  /// Precarga la auditoría de vulnerabilidades para este host.
  final ValueChanged<NmapHost>? onAuditVulnerabilities;

  static const int _maxRenderedPorts = 300;
  static const int _maxRenderedHops = 30;

  @override
  Widget build(BuildContext context) {
    final renderedPorts = host.ports.take(_maxRenderedPorts).toList();
    final renderedHops = host.trace.take(_maxRenderedHops).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (showHeader) ...[
          Row(
            children: [
              if (showBackButton) ...[
                DdIconButton(
                  icon: Icons.arrow_back,
                  size: 40,
                  onPressed: onBack,
                ),
                const SizedBox(width: DdSpacing.sm),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    DdText(
                      host.displayName,
                      variant: DdTextVariant.body,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (host.hostnames.isNotEmpty)
                      DdText(
                        host.address,
                        variant: DdTextVariant.caption,
                        color: AppColors.textSecondary,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      )
                    else
                      DdText(
                        _statusLabel(host.status),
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
              if (total > 1) ...[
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
            ],
          ),
          const SizedBox(height: DdSpacing.sm),
        ],
        Expanded(
          child: DdScrollArea(
            key: ValueKey('nmap-host-detail-scroll-${host.address}'),
            buttonSize: 40,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _summary(),
                if (onAuditVulnerabilities != null) _auditCta(),
                if (host.vulnerabilities.isNotEmpty) ...[
                  const SizedBox(height: DdSpacing.sm),
                  _vulnerabilities(),
                ],
                if (onRescanHost != null || onRunSuggestion != null) ...[
                  const SizedBox(height: DdSpacing.sm),
                  _scanAgain(),
                ],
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
    return DdExpansionPanel(
      title: 'Resumen',
      subtitle: host.hostnames.isEmpty ? null : host.address,
      icon: Icons.info_outline,
      initiallyExpanded: true,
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
          if (host.bestOs == null)
            const DdInfoRow(label: 'SO', value: 'No detectado')
          else ...[
            const SizedBox(height: DdSpacing.xs),
            NmapOsBadge(host: host),
          ],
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

  String _cveSummary(List<String> cves) {
    const limit = 3;
    final shown = cves.take(limit).join(', ');
    return cves.length > limit ? '$shown +${cves.length - limit}' : shown;
  }

  Widget _vulnerabilities() {
    final vulnerabilities = host.vulnerabilities;
    return DdExpansionPanel(
      title: 'Vulnerabilidades (${vulnerabilities.length})',
      subtitle: host.cves.isEmpty
          ? 'Hallazgos de scripts NSE'
          : _cveSummary(host.cves),
      icon: Icons.warning_amber_outlined,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var index = 0; index < vulnerabilities.length; index++) ...[
            if (index > 0) const SizedBox(height: DdSpacing.xs),
            _VulnerabilityEntry(vulnerability: vulnerabilities[index]),
          ],
        ],
      ),
    );
  }

  Widget _auditCta() {
    return Padding(
      padding: const EdgeInsets.only(top: DdSpacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          DdButton(
            key: const ValueKey<String>('nmap-audit-host'),
            label: 'Auditoría profunda de vulnerabilidades',
            icon: Icons.security,
            onPressed: () => onAuditVulnerabilities!(host),
          ),
          const SizedBox(height: DdSpacing.xs),
          const DdText(
            'Abre Vulnerabilidades con este host, sus puertos abiertos y sus '
            'servicios web. Precarga el perfil profundo; no inicia el escaneo '
            'automáticamente.',
            variant: DdTextVariant.caption,
            color: AppColors.textSecondary,
          ),
        ],
      ),
    );
  }

  Widget _scanAgain() {
    return DdExpansionPanel(
      title: 'Repetir escaneo',
      subtitle: 'Sugerencias para ${host.address}',
      icon: Icons.replay_outlined,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (onRescanHost != null) ...[
            DdButton(
              label: 'Escanear este host de nuevo',
              icon: Icons.my_location,
              dense: true,
              onPressed: () => onRescanHost!(host),
            ),
            const SizedBox(height: DdSpacing.xs),
            const DdText(
              'Abre el primer paso con la IP de este host ya seleccionada.',
              variant: DdTextVariant.caption,
              color: AppColors.textSecondary,
            ),
          ],
          if (onRunSuggestion != null) ...[
            const SizedBox(height: DdSpacing.sm),
            const DdText(
              'Comandos sugeridos para obtener más información:',
              variant: DdTextVariant.label,
            ),
            const SizedBox(height: DdSpacing.xs),
            for (final suggestion in NmapHostSuggestion.values) ...[
              _SuggestionTile(
                suggestion: suggestion,
                target: host.address,
                onTap: () =>
                    onRunSuggestion!(suggestion.configFor(host.address)),
              ),
              if (suggestion != NmapHostSuggestion.values.last)
                const SizedBox(height: DdSpacing.xs),
            ],
          ],
        ],
      ),
    );
  }

  Widget _ports(List<NmapPort> ports) {
    final open = ports.where((port) => port.isOpen).length;
    return DdExpansionPanel(
      title: 'Puertos (${host.ports.length})',
      subtitle: ports.isEmpty
          ? 'Sin puertos reportados'
          : '$open abiertos · toca un puerto para ver scripts y CPE',
      icon: Icons.lan_outlined,
      initiallyExpanded: true,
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
              if (index > 0) const SizedBox(height: DdSpacing.xs),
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
    return DdExpansionPanel(
      title: 'Sistema operativo',
      subtitle: '${host.osMatches.length} coincidencias',
      icon: Icons.memory,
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
    return DdExpansionPanel(
      title: 'Scripts NSE (${host.scripts.length})',
      subtitle: 'Salida de los scripts a nivel de host',
      icon: Icons.code,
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
    return DdExpansionPanel(
      title: 'Ruta (${host.trace.length} saltos)',
      subtitle: 'Trazado de la ruta hasta el host',
      icon: Icons.route_outlined,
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
    final details = <String>[
      if (port.reason != null) port.reason!,
      if (port.cpes.isNotEmpty) '${port.cpes.length} CPE',
      if (port.scripts.isNotEmpty) '${port.scripts.length} scripts',
    ];
    return DdExpansionPanel(
      title: '${port.label} · ${port.state}',
      subtitle: details.isEmpty
          ? port.serviceLabel
          : '${port.serviceLabel} · ${details.join(' · ')}',
      icon: port.isOpen ? Icons.lock_open_outlined : Icons.lock_outline,
      titleColor: stateColor,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (port.reason != null)
            DdText(
              'Motivo: ${port.reason!}',
              variant: DdTextVariant.caption,
              color: AppColors.textSecondary,
            ),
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

class _VulnerabilityEntry extends StatelessWidget {
  const _VulnerabilityEntry({required this.vulnerability});

  final NmapVulnerability vulnerability;

  @override
  Widget build(BuildContext context) {
    final color = _severityColor(vulnerability.severity);
    final subtitle = <String>[
      vulnerability.severity.label,
      vulnerability.scriptId,
      vulnerability.sourceLabel,
      if (vulnerability.cves.isNotEmpty) '${vulnerability.cves.length} CVE',
    ].join(' · ');
    return DdExpansionPanel(
      title: vulnerability.title,
      subtitle: subtitle,
      icon: Icons.warning_amber,
      titleColor: color,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (vulnerability.cves.isNotEmpty)
            Wrap(
              spacing: DdSpacing.xs,
              runSpacing: 2,
              children: [
                for (final cve in vulnerability.cves.take(12))
                  DdText(
                    cve,
                    variant: DdTextVariant.mono,
                    color: AppColors.danger,
                  ),
                if (vulnerability.cves.length > 12)
                  DdText(
                    '+${vulnerability.cves.length - 12} CVE más',
                    variant: DdTextVariant.caption,
                    color: AppColors.textSecondary,
                  ),
              ],
            ),
          if (vulnerability.details.isNotEmpty) ...[
            const SizedBox(height: 2),
            DdText(
              _clipDetails(vulnerability.details),
              variant: DdTextVariant.mono,
              color: AppColors.textSecondary,
            ),
          ],
        ],
      ),
    );
  }

  Color _severityColor(NmapVulnerabilitySeverity severity) {
    return switch (severity) {
      NmapVulnerabilitySeverity.critical ||
      NmapVulnerabilitySeverity.high => AppColors.danger,
      NmapVulnerabilitySeverity.medium => AppColors.warning,
      NmapVulnerabilitySeverity.low => AppColors.info,
      NmapVulnerabilitySeverity.unknown => AppColors.textSecondary,
    };
  }

  String _clipDetails(String details) {
    final lines = details.split('\n');
    if (lines.length > 12) {
      return '${lines.take(12).join('\n')}\n…';
    }
    return details;
  }
}

class _SuggestionTile extends StatelessWidget {
  const _SuggestionTile({
    required this.suggestion,
    required this.target,
    required this.onTap,
  });

  final NmapHostSuggestion suggestion;
  final String target;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: '${suggestion.label} sobre $target',
      child: Material(
        color: AppColors.surfaceAlt,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(10),
          child: Container(
            constraints: const BoxConstraints(minHeight: 48),
            padding: const EdgeInsets.all(DdSpacing.sm),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AppColors.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: DdText(
                        suggestion.label,
                        variant: DdTextVariant.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const Icon(
                      Icons.play_arrow,
                      color: AppColors.primary,
                      size: 18,
                    ),
                  ],
                ),
                DdText(
                  suggestion.description,
                  variant: DdTextVariant.caption,
                  color: AppColors.textSecondary,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                DdText(
                  suggestion.commandFor(target),
                  variant: DdTextVariant.mono,
                  color: AppColors.primary,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
