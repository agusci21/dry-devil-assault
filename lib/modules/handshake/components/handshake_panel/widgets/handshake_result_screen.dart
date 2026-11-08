import 'package:flutter/material.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_alert.dart';
import 'package:dry_devil/core/widgets/dd_button.dart';
import 'package:dry_devil/core/widgets/dd_expansion_panel.dart';
import 'package:dry_devil/core/widgets/dd_icon_button.dart';
import 'package:dry_devil/core/widgets/dd_panel.dart';
import 'package:dry_devil/core/widgets/dd_scroll_area.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';
import 'package:dry_devil/modules/handshake/components/handshake_panel/widgets/handshake_metrics.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_session.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_stats.dart';

/// Captured-hash summary. Shared by the live result and the saved history.
final class HandshakeResultScreen extends StatelessWidget {
  const HandshakeResultScreen({
    super.key,
    required this.title,
    required this.subtitle,
    required this.stats,
    required this.conversion,
    required this.hashPath,
    required this.conversionError,
    this.capturePath,
    required this.saved,
    this.warning,
    this.onBack,
    this.onNew,
    this.onEdit,
  });

  final String title;
  final String subtitle;
  final HandshakeStats stats;
  final HandshakeConversion? conversion;
  final String? hashPath;
  final String? conversionError;
  final String? capturePath;
  final bool saved;
  final String? warning;
  final VoidCallback? onBack;
  final VoidCallback? onNew;
  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context) {
    final conversion = this.conversion;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (onBack != null) ...[
          Row(
            children: [
              DdIconButton(
                icon: Icons.chevron_left,
                size: DdLayout.isCompact(context) ? 40 : 48,
                onPressed: onBack,
              ),
              const SizedBox(width: DdSpacing.xs),
              Expanded(
                child: DdText(
                  'Resultado de la captura',
                  variant: DdTextVariant.label,
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
          const SizedBox(height: DdSpacing.xs),
        ],
        DdText(title, variant: DdTextVariant.heading, maxLines: 2),
        DdText(
          subtitle,
          variant: DdTextVariant.caption,
          color: AppColors.textSecondary,
          maxLines: 2,
        ),
        const SizedBox(height: DdSpacing.sm),
        HandshakeMetrics(stats: stats),
        const SizedBox(height: DdSpacing.sm),
        Expanded(
          child: DdScrollArea(
            buttonSize: 40,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (conversionError != null) ...[
                  DdAlert(message: conversionError!),
                  const SizedBox(height: DdSpacing.sm),
                ],
                if (warning != null) ...[
                  DdAlert(message: warning!),
                  const SizedBox(height: DdSpacing.sm),
                ],
                if (conversion == null || !conversion.hasHashes) ...[
                  _NoHashesPanel(stats: stats),
                ] else ...[
                  DdExpansionPanel(
                    title: 'Redes capturadas',
                    subtitle:
                        '${conversion.hashCount} hashes · '
                        '${conversion.essidCount} ESSID',
                    icon: Icons.wifi_lock,
                    initiallyExpanded: true,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (final network in conversion.networks) ...[
                          _NetworkTile(network: network),
                          const SizedBox(height: DdSpacing.xs),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: DdSpacing.sm),
                  if (hashPath != null)
                    DdPanel(
                      title: 'Archivo de hashes',
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          DdText(
                            hashPath!,
                            variant: DdTextVariant.mono,
                            color: AppColors.textSecondary,
                          ),
                          const SizedBox(height: DdSpacing.xs),
                          DdText(
                            capturePath == null
                                ? 'Listo para hashcat -m 22000. El pcapng '
                                      'temporal se eliminó para ahorrar espacio.'
                                : 'Listo para hashcat -m 22000. El volcado '
                                      'crudo también se conserva.',
                            variant: DdTextVariant.caption,
                            color: AppColors.textSecondary,
                          ),
                        ],
                      ),
                    ),
                  const SizedBox(height: DdSpacing.sm),
                ],
                if (capturePath != null) ...[
                  _RawCapturePanel(
                    path: capturePath!,
                    hasHashes: conversion?.hasHashes ?? false,
                  ),
                  const SizedBox(height: DdSpacing.sm),
                ],
                if (saved)
                  const DdText(
                    'Guardado en el historial.',
                    variant: DdTextVariant.caption,
                    color: AppColors.success,
                  ),
                if (onNew != null || onEdit != null) ...[
                  const SizedBox(height: DdSpacing.sm),
                  if (onNew != null)
                    DdButton(
                      label: 'Nueva captura',
                      icon: Icons.add,
                      onPressed: onNew,
                    ),
                  if (onEdit != null) ...[
                    const SizedBox(height: DdSpacing.xs),
                    DdButton(
                      label: 'Editar y repetir',
                      icon: Icons.edit_outlined,
                      dense: true,
                      onPressed: onEdit,
                    ),
                  ],
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _RawCapturePanel extends StatelessWidget {
  const _RawCapturePanel({required this.path, required this.hasHashes});

  final String path;
  final bool hasHashes;

  @override
  Widget build(BuildContext context) {
    final isPcapng = path.toLowerCase().endsWith('.pcapng');
    final message = isPcapng
        ? hasHashes
              ? 'El volcado .pcapng se conserva además del .22000. Se escribe '
                    'desde el inicio de la captura.'
              : 'El volcado .pcapng se conserva aunque la captura se haya '
                    'detenido o el equipo se haya apagado. hcxpcapngtool puede '
                    'convertirlo más tarde.'
        : 'No hay hcxpcapngtool instalado, así que no se generó el .22000. El '
              'volcado .cap se conserva y puede convertirse cuando instales '
              'hcxtools.';
    return DdPanel(
      title: isPcapng ? 'Captura cruda (.pcapng)' : 'Captura guardada (.cap)',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DdText(
            path,
            variant: DdTextVariant.mono,
            color: AppColors.textSecondary,
          ),
          const SizedBox(height: DdSpacing.xs),
          DdText(
            message,
            variant: DdTextVariant.caption,
            color: AppColors.textSecondary,
          ),
        ],
      ),
    );
  }
}

class _NoHashesPanel extends StatelessWidget {
  const _NoHashesPanel({required this.stats});

  final HandshakeStats stats;

  @override
  Widget build(BuildContext context) {
    return DdPanel(
      title: 'Sin hashes capturados',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DdText(
            stats.hasCapture
                ? 'Se vieron mensajes EAPOL/PMKID, pero hcxpcapngtool no pudo '
                      'formar un hash completo. Prueba a capturar más tiempo.'
                : 'No se capturó ningún handshake ni PMKID. Acércate al AP, '
                      'aumenta la duración o usa el modo activo.',
            variant: DdTextVariant.body,
            color: AppColors.textSecondary,
          ),
          const SizedBox(height: DdSpacing.xs),
          const DdText(
            'Consejos: fija el canal correcto, mantén el adaptador en monitor '
            'mode y espera a que un cliente se conecte o reconecte.',
            variant: DdTextVariant.caption,
            color: AppColors.textSecondary,
          ),
        ],
      ),
    );
  }
}

class _NetworkTile extends StatelessWidget {
  const _NetworkTile({required this.network});

  final HandshakeNetwork network;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(DdSpacing.sm),
      decoration: BoxDecoration(
        color: AppColors.surfaceAlt,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DdText(
            network.ssid,
            variant: DdTextVariant.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          DdText(
            network.bssid,
            variant: DdTextVariant.mono,
            color: AppColors.textSecondary,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 2),
          DdText(
            '${network.eapolCount} EAPOL · ${network.pmkidCount} PMKID',
            variant: DdTextVariant.caption,
            color: AppColors.success,
          ),
        ],
      ),
    );
  }
}
