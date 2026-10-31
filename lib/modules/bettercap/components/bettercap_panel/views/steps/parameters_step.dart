import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_button.dart';
import 'package:dry_devil/core/widgets/dd_expansion_panel.dart';
import 'package:dry_devil/core/widgets/dd_scroll_area.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';
import 'package:dry_devil/modules/bettercap/components/bettercap_panel/cubit/bettercap_cubit.dart';
import 'package:dry_devil/modules/bettercap/components/bettercap_panel/cubit/bettercap_state.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_parameters.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_plan_draft.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_technique.dart';

/// Paso 4 del asistente de plan: parámetros por técnica.
///
/// Solo muestra los controles de las técnicas elegidas. Todo es táctil (sin
/// texto libre) y actualiza el borrador con [BettercapCubit.updateDraft]. Los
/// ajustes menos frecuentes viven en `Opciones avanzadas` al final del paso.
final class BettercapParametersStep extends StatelessWidget {
  const BettercapParametersStep({super.key, required this.cubit});

  final BettercapCubit cubit;

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<BettercapCubit, BettercapState>(
      bloc: cubit,
      builder: (context, state) {
        final draft = state.draft;
        final techniques = draft.techniques;
        final arp = techniques.contains(BettercapTechnique.arpSpoof);
        final sniff = techniques.contains(BettercapTechnique.netSniff);
        final dns = techniques.contains(BettercapTechnique.dnsSpoof);
        final http = techniques.contains(BettercapTechnique.httpProxy);
        final https = techniques.contains(BettercapTechnique.httpsProxy);
        final hasAdvanced = arp || sniff || dns || http || https;

        return DdScrollArea(
          key: const ValueKey<String>('bettercap-step-parameters'),
          buttonSize: 40,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (techniques.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: DdSpacing.sm),
                  child: DdText(
                    'Selecciona al menos una técnica para configurarla.',
                    variant: DdTextVariant.caption,
                    color: AppColors.warning,
                  ),
                ),
              if (arp)
                _Section(
                  title: 'ARP spoof',
                  children: [
                    DdButton(
                      key: const ValueKey<String>('bettercap-arp-fullduplex'),
                      label:
                          'Full duplex: ${draft.arp.fullDuplex ? 'Sí' : 'No'}',
                      dense: true,
                      selected: draft.arp.fullDuplex,
                      onPressed: () => _updateArp(
                        draft,
                        draft.arp.copyWith(fullDuplex: !draft.arp.fullDuplex),
                      ),
                    ),
                    const SizedBox(height: DdSpacing.xs),
                    DdButton(
                      key: const ValueKey<String>('bettercap-arp-internal'),
                      label:
                          'Internal (gateway): '
                          '${draft.arp.internal ? 'Sí' : 'No'}',
                      dense: true,
                      selected: draft.arp.internal,
                      onPressed: () => _updateArp(
                        draft,
                        draft.arp.copyWith(internal: !draft.arp.internal),
                      ),
                    ),
                  ],
                ),
              if (sniff)
                _Section(
                  title: 'Sniff',
                  children: [
                    DdButton(
                      key: const ValueKey<String>('bettercap-sniff-verbose'),
                      label: 'Verbose: ${draft.sniff.verbose ? 'Sí' : 'No'}',
                      dense: true,
                      selected: draft.sniff.verbose,
                      onPressed: () => _updateSniff(
                        draft,
                        draft.sniff.copyWith(verbose: !draft.sniff.verbose),
                      ),
                    ),
                    const SizedBox(height: DdSpacing.xs),
                    DdButton(
                      key: const ValueKey<String>('bettercap-sniff-local'),
                      label: 'Solo local: ${draft.sniff.local ? 'Sí' : 'No'}',
                      dense: true,
                      selected: draft.sniff.local,
                      onPressed: () => _updateSniff(
                        draft,
                        draft.sniff.copyWith(local: !draft.sniff.local),
                      ),
                    ),
                    const SizedBox(height: DdSpacing.xs),
                    const DdText(
                      'Filtro BPF',
                      variant: DdTextVariant.caption,
                      color: AppColors.textSecondary,
                    ),
                    const SizedBox(height: DdSpacing.xs),
                    Wrap(
                      spacing: DdSpacing.xs,
                      runSpacing: DdSpacing.xs,
                      children: [
                        for (final filter in NetSniffOptions.filterPresets)
                          SizedBox(
                            width: 200,
                            child: DdButton(
                              key: ValueKey<String>(
                                'bettercap-sniff-filter-'
                                '${NetSniffOptions.filterPresets.indexOf(filter)}',
                              ),
                              label: filter,
                              dense: true,
                              selected: draft.sniff.filter == filter,
                              onPressed: () => _updateSniff(
                                draft,
                                draft.sniff.copyWith(filter: filter),
                              ),
                            ),
                          ),
                        SizedBox(
                          width: 200,
                          child: DdButton(
                            key: const ValueKey<String>(
                              'bettercap-sniff-filter-none',
                            ),
                            label: 'Sin filtro',
                            dense: true,
                            selected: draft.sniff.filter.trim().isEmpty,
                            onPressed: () => _updateSniff(
                              draft,
                              draft.sniff.copyWith(filter: ''),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              if (dns)
                _Section(
                  title: 'DNS spoof',
                  children: [
                    const DdText(
                      'Dominios (1..3)',
                      variant: DdTextVariant.caption,
                      color: AppColors.textSecondary,
                    ),
                    const SizedBox(height: DdSpacing.xs),
                    Wrap(
                      spacing: DdSpacing.xs,
                      runSpacing: DdSpacing.xs,
                      children: [
                        for (final domain in DnsDomainPresets.values)
                          SizedBox(
                            width: 140,
                            child: DdButton(
                              key: ValueKey<String>(
                                'bettercap-dns-domain-$domain',
                              ),
                              label: domain,
                              dense: true,
                              selected: draft.dns.domains.contains(domain),
                              onPressed: () => _toggleDomain(draft, domain),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: DdSpacing.sm),
                    const DdText(
                      'Dirección',
                      variant: DdTextVariant.caption,
                      color: AppColors.textSecondary,
                    ),
                    const SizedBox(height: DdSpacing.xs),
                    Wrap(
                      spacing: DdSpacing.xs,
                      runSpacing: DdSpacing.xs,
                      children: [
                        for (final mode in AddressMode.values)
                          SizedBox(
                            width: 140,
                            child: DdButton(
                              key: ValueKey<String>(
                                'bettercap-dns-address-${mode.name}',
                              ),
                              label: mode.label,
                              dense: true,
                              selected: draft.dns.addressMode == mode,
                              onPressed: () => cubit.updateDraft(
                                draft.copyWith(
                                  dns: draft.dns.copyWith(addressMode: mode),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: DdSpacing.xs),
                    DdButton(
                      key: const ValueKey<String>('bettercap-dns-all'),
                      label: 'Spoofear todo: ${draft.dns.all ? 'Sí' : 'No'}',
                      dense: true,
                      selected: draft.dns.all,
                      onPressed: () => cubit.updateDraft(
                        draft.copyWith(
                          dns: draft.dns.copyWith(all: !draft.dns.all),
                        ),
                      ),
                    ),
                  ],
                ),
              if (http)
                _Section(
                  title: 'Proxy HTTP',
                  children: [
                    _PortChoices(
                      keyPrefix: 'bettercap-http-port',
                      ports: ProxyOptions.httpPorts,
                      current: draft.http.port,
                      onSelected: (port) => cubit.updateDraft(
                        draft.copyWith(http: draft.http.copyWith(port: port)),
                      ),
                    ),
                    const SizedBox(height: DdSpacing.xs),
                    DdButton(
                      key: const ValueKey<String>('bettercap-http-redirect'),
                      label: 'Redirigir: ${draft.http.redirect ? 'Sí' : 'No'}',
                      dense: true,
                      selected: draft.http.redirect,
                      onPressed: () => cubit.updateDraft(
                        draft.copyWith(
                          http: draft.http.copyWith(
                            redirect: !draft.http.redirect,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              if (https)
                _Section(
                  title: 'Proxy HTTPS',
                  children: [
                    _PortChoices(
                      keyPrefix: 'bettercap-https-port',
                      ports: ProxyOptions.httpsPorts,
                      current: draft.https.port,
                      onSelected: (port) => cubit.updateDraft(
                        draft.copyWith(https: draft.https.copyWith(port: port)),
                      ),
                    ),
                    const SizedBox(height: DdSpacing.xs),
                    DdButton(
                      key: const ValueKey<String>('bettercap-https-redirect'),
                      label: 'Redirigir: ${draft.https.redirect ? 'Sí' : 'No'}',
                      dense: true,
                      selected: draft.https.redirect,
                      onPressed: () => cubit.updateDraft(
                        draft.copyWith(
                          https: draft.https.copyWith(
                            redirect: !draft.https.redirect,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              if (hasAdvanced)
                DdExpansionPanel(
                  key: const ValueKey<String>('bettercap-parameters-advanced'),
                  title: 'Opciones avanzadas',
                  icon: Icons.tune,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (arp) ...[
                        _ChoiceLabel('Intervalo ARP'),
                        Wrap(
                          spacing: DdSpacing.xs,
                          runSpacing: DdSpacing.xs,
                          children: [
                            for (final interval
                                in ArpSpoofOptions.intervalPresets)
                              SizedBox(
                                width: 100,
                                child: DdButton(
                                  key: ValueKey<String>(
                                    'bettercap-arp-interval-$interval',
                                  ),
                                  label: '$interval ms',
                                  dense: true,
                                  selected: draft.arp.intervalMs == interval,
                                  onPressed: () => _updateArp(
                                    draft,
                                    draft.arp.copyWith(intervalMs: interval),
                                  ),
                                ),
                              ),
                            SizedBox(
                              width: 100,
                              child: DdButton(
                                key: const ValueKey<String>(
                                  'bettercap-arp-interval-none',
                                ),
                                label: 'Sin',
                                dense: true,
                                selected: draft.arp.intervalMs == null,
                                onPressed: () => _updateArp(
                                  draft,
                                  draft.arp.copyWith(intervalMs: null),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: DdSpacing.sm),
                      ],
                      if (sniff) ...[
                        DdButton(
                          key: const ValueKey<String>(
                            'bettercap-sniff-savepcap',
                          ),
                          label:
                              'Guardar PCAP: '
                              '${draft.sniff.savePcap ? 'Sí' : 'No'}',
                          dense: true,
                          selected: draft.sniff.savePcap,
                          onPressed: () => _updateSniff(
                            draft,
                            draft.sniff.copyWith(
                              savePcap: !draft.sniff.savePcap,
                            ),
                          ),
                        ),
                        const SizedBox(height: DdSpacing.sm),
                      ],
                      if (dns) ...[
                        _ChoiceLabel('TTL DNS'),
                        Wrap(
                          spacing: DdSpacing.xs,
                          runSpacing: DdSpacing.xs,
                          children: [
                            for (final ttl in DnsSpoofOptions.ttlPresets)
                              SizedBox(
                                width: 100,
                                child: DdButton(
                                  key: ValueKey<String>(
                                    'bettercap-dns-ttl-$ttl',
                                  ),
                                  label: '$ttl',
                                  dense: true,
                                  selected: draft.dns.ttl == ttl,
                                  onPressed: () => cubit.updateDraft(
                                    draft.copyWith(
                                      dns: draft.dns.copyWith(ttl: ttl),
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: DdSpacing.sm),
                      ],
                      if (http) ...[
                        DdButton(
                          key: const ValueKey<String>(
                            'bettercap-http-sslstrip',
                          ),
                          label:
                              'SSL strip HTTP: '
                              '${draft.http.sslstrip ? 'Sí' : 'No'}',
                          dense: true,
                          selected: draft.http.sslstrip,
                          onPressed: () => cubit.updateDraft(
                            draft.copyWith(
                              http: draft.http.copyWith(
                                sslstrip: !draft.http.sslstrip,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: DdSpacing.sm),
                      ],
                      if (https)
                        DdButton(
                          key: const ValueKey<String>(
                            'bettercap-https-sslstrip',
                          ),
                          label:
                              'SSL strip HTTPS: '
                              '${draft.https.sslstrip ? 'Sí' : 'No'}',
                          dense: true,
                          selected: draft.https.sslstrip,
                          onPressed: () => cubit.updateDraft(
                            draft.copyWith(
                              https: draft.https.copyWith(
                                sslstrip: !draft.https.sslstrip,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  void _updateArp(BettercapPlanDraft draft, ArpSpoofOptions arp) {
    cubit.updateDraft(draft.copyWith(arp: arp));
  }

  void _updateSniff(BettercapPlanDraft draft, NetSniffOptions sniff) {
    cubit.updateDraft(draft.copyWith(sniff: sniff));
  }

  /// Alterna un dominio respetando el mínimo de uno y el orden fijo.
  void _toggleDomain(BettercapPlanDraft draft, String domain) {
    final current = draft.dns.domains;
    final next = current.contains(domain)
        ? [
            for (final value in current)
              if (value != domain) value,
          ]
        : [...current, domain];
    if (next.isEmpty) return;
    if (next.length > DnsDomainPresets.values.length) return;
    cubit.updateDraft(
      draft.copyWith(
        dns: draft.dns.copyWith(domains: DnsDomainPresets.ordered(next)),
      ),
    );
  }
}

/// Encabezado de sección con sus controles.
class _Section extends StatelessWidget {
  const _Section({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: DdSpacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          DdText(title, variant: DdTextVariant.label, color: AppColors.primary),
          const SizedBox(height: DdSpacing.xs),
          ...children,
        ],
      ),
    );
  }
}

/// Etiqueta compacta para un grupo de opciones.
class _ChoiceLabel extends StatelessWidget {
  const _ChoiceLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: DdSpacing.xs),
      child: DdText(
        text,
        variant: DdTextVariant.caption,
        color: AppColors.textSecondary,
      ),
    );
  }
}

/// Botones de puerto permitidos para un proxy.
class _PortChoices extends StatelessWidget {
  const _PortChoices({
    required this.keyPrefix,
    required this.ports,
    required this.current,
    required this.onSelected,
  });

  final String keyPrefix;
  final List<int> ports;
  final int current;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: DdSpacing.xs,
      runSpacing: DdSpacing.xs,
      children: [
        for (final port in ports)
          SizedBox(
            width: 140,
            child: DdButton(
              key: ValueKey<String>('$keyPrefix-$port'),
              label: 'Puerto $port',
              dense: true,
              selected: current == port,
              onPressed: () => onSelected(port),
            ),
          ),
      ],
    );
  }
}
