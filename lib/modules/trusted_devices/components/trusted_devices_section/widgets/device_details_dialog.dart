// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/formatters/format.dart';
import 'package:dry_devil/core/widgets/dd_button.dart';
import 'package:dry_devil/core/widgets/dd_info_row.dart';
import 'package:dry_devil/core/widgets/dd_panel.dart';
import 'package:dry_devil/core/widgets/dd_scroll_area.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';
import 'package:dry_devil/modules/trusted_devices/entities/trusted_device.dart';

/// Diálogo con los datos completos de un dispositivo de confianza.
///
/// La huella se muestra entera (sin truncar) porque es el dato que el operador
/// compara con el otro equipo. Solo renderiza [device]; no ejecuta acciones de
/// dominio.
final class DeviceDetailsDialog extends StatelessWidget {
  const DeviceDetailsDialog({super.key, required this.device});

  final TrustedDevice device;

  /// Espacio fijo que ocupan el título y el padding del panel en compacto.
  static const double _compactPanelChrome = 56;

  @override
  Widget build(BuildContext context) {
    final rows = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DdInfoRow(label: 'ID', value: device.deviceId, mono: true),
        DdInfoRow(
          label: 'Transporte',
          value: device.transport == TrustTransport.http ? 'HTTP' : 'Bluetooth',
        ),
        const SizedBox(height: DdSpacing.xs),
        const DdText('Huella', variant: DdTextVariant.label),
        const SizedBox(height: DdSpacing.xs),
        DdText(device.fingerprint, variant: DdTextVariant.mono),
        const SizedBox(height: DdSpacing.xs),
        DdInfoRow(label: 'Vinculado', value: Format.dateTime(device.pairedAt)),
        DdInfoRow(
          label: 'Último visto',
          value: Format.dateTime(device.lastSeenAt),
        ),
        const SizedBox(height: DdSpacing.md),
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
}
