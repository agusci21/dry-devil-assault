// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/formatters/format.dart';
import 'package:dry_devil/core/widgets/dd_button.dart';
import 'package:dry_devil/core/widgets/dd_info_row.dart';
import 'package:dry_devil/core/widgets/dd_panel.dart';
import 'package:dry_devil/core/widgets/dd_scroll_area.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';
import 'package:dry_devil/modules/trusted_devices/entities/trusted_endpoint.dart';
import 'package:dry_devil/modules/trusted_devices/entities/trusted_device.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_protocol/pairing_domains.dart';

/// Diálogo con los datos completos de un dispositivo de confianza.
///
/// Muestra la identidad completa (nunca la clave pública), los endpoints y las
/// fechas. Las acciones de ping delegan en [onPing]; desvincular vive en la
/// tarjeta del dispositivo.
final class DeviceDetailsDialog extends StatelessWidget {
  const DeviceDetailsDialog({
    super.key,
    required this.device,
    required this.onPing,
  });

  final TrustedDevice device;
  final void Function(PairingTransport) onPing;

  /// Espacio fijo que ocupan el título y el padding del panel en compacto.
  static const double _compactPanelChrome = 56;

  @override
  Widget build(BuildContext context) {
    final httpEndpoint = _endpoint(PairingTransport.http);
    final btEndpoint = _endpoint(PairingTransport.bt);

    final rows = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DdInfoRow(label: 'GUID', value: device.deviceId, mono: true),
        DdInfoRow(
          label: 'Transporte',
          value: device.transport == TrustTransport.http ? 'HTTP' : 'Bluetooth',
        ),
        const SizedBox(height: DdSpacing.xs),
        const DdText('Huella', variant: DdTextVariant.label),
        const SizedBox(height: DdSpacing.xs),
        DdText(device.fingerprint, variant: DdTextVariant.mono),
        const SizedBox(height: DdSpacing.sm),
        const DdText('Endpoints', variant: DdTextVariant.label),
        if (httpEndpoint != null)
          DdInfoRow(
            label: 'HTTP',
            value: '${httpEndpoint.host}:${httpEndpoint.port}',
            mono: true,
          )
        else if (device.address != null)
          DdInfoRow(
            label: 'HTTP',
            value: '${device.address}:${device.port ?? '—'}',
            mono: true,
          ),
        if (btEndpoint != null)
          DdInfoRow(label: 'Bluetooth', value: btEndpoint.host, mono: true),
        if (device.endpoints.isEmpty && device.address == null)
          const DdInfoRow(label: 'Endpoints', value: '—'),
        const SizedBox(height: DdSpacing.sm),
        DdInfoRow(label: 'Vinculado', value: Format.dateTime(device.pairedAt)),
        DdInfoRow(
          label: 'Último visto',
          value: Format.dateTime(device.lastSeenAt),
        ),
        if (httpEndpoint != null || btEndpoint != null) ...[
          const SizedBox(height: DdSpacing.md),
          Row(
            children: [
              if (httpEndpoint != null)
                Expanded(
                  child: DdButton(
                    label: 'Ping HTTP',
                    icon: Icons.language,
                    dense: true,
                    onPressed: () => onPing(PairingTransport.http),
                  ),
                ),
              if (httpEndpoint != null && btEndpoint != null)
                const SizedBox(width: DdSpacing.sm),
              if (btEndpoint != null)
                Expanded(
                  child: Row(
                    children: [
                      const _TransportBullet(color: AppColors.trustBluetooth),
                      const SizedBox(width: DdSpacing.xs),
                      Expanded(
                        child: DdButton(
                          label: 'Ping BT',
                          icon: Icons.bluetooth,
                          dense: true,
                          onPressed: () => onPing(PairingTransport.bt),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ],
        const SizedBox(height: DdSpacing.sm),
        DdButton(label: 'Cerrar', onPressed: () => Navigator.of(context).pop()),
      ],
    );

    // En el LCD 480x320 la huella completa puede ocupar varias líneas; si el
    // contenido no entra, el área se desplaza con controles visibles.
    final content = DdLayout.isCompact(context)
        ? ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight:
                  MediaQuery.sizeOf(context).height * 0.8 - _compactPanelChrome,
            ),
            child: DdScrollArea(
              hideControlsWhenNotScrollable: true,
              buttonSize: 40,
              child: rows,
            ),
          )
        : rows;

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.all(DdSpacing.md),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: DdPanel(title: 'Detalles del dispositivo', child: content),
      ),
    );
  }

  TrustedEndpoint? _endpoint(PairingTransport transport) {
    for (final endpoint in device.endpoints) {
      if (endpoint.transport == transport) {
        return endpoint;
      }
    }
    return null;
  }
}

/// Bullet circular del transporte para los botones de ping.
final class _TransportBullet extends StatelessWidget {
  const _TransportBullet({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    width: 10,
    height: 10,
    decoration: BoxDecoration(shape: BoxShape.circle, color: color),
  );
}
