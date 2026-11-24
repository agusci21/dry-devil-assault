// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_button.dart';
import 'package:dry_devil/core/widgets/dd_panel.dart';
import 'package:dry_devil/core/widgets/dd_scroll_area.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';
import 'package:dry_devil/modules/trusted_devices/entities/pairing_session.dart';
import 'package:dry_devil/modules/trusted_devices/entities/trusted_device.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_protocol/pairing_domains.dart';

/// Acción elegida en [IncomingPairingDialog].
enum IncomingPairingAction { review, reject }

/// Aviso modal de una solicitud de vinculación recibida.
///
/// No confirma nada por sí solo: muestra quién pide el pareo y el transporte
/// (verde HTTP, azul Bluetooth) para que el operador decida revisar la sesión
/// o rechazarla. La confirmación sigue viviendo en el panel de pareo, donde se
/// compara el SAS en ambos equipos.
final class IncomingPairingDialog extends StatelessWidget {
  const IncomingPairingDialog({super.key, required this.session});

  final PairingSessionView session;

  @override
  Widget build(BuildContext context) {
    final bluetooth = session.transport == PairingTransport.bt;
    final color = bluetooth ? AppColors.trustBluetooth : AppColors.trustHttp;
    final peer = session.peerName.trim().isEmpty
        ? (session.peerDeviceId.isEmpty
              ? 'Equipo desconocido'
              : session.peerDeviceId)
        : session.peerName.trim();
    final endpoint = session.peerEndpoints.isEmpty
        ? null
        : session.peerEndpoints.first;
    final address = endpoint == null
        ? null
        : endpoint.transport == PairingTransport.http
        ? '${endpoint.host}:${endpoint.port ?? 8768}'
        : endpoint.host;
    final transportLabel = bluetooth ? 'Bluetooth' : 'HTTP';
    final roleLabel = session.peerRole == TrustedDeviceRole.client
        ? 'Cliente'
        : 'Dry Devil';

    final content = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(shape: BoxShape.circle, color: color),
            ),
            const SizedBox(width: DdSpacing.sm),
            Expanded(
              child: DdText(
                address == null ? transportLabel : '$transportLabel · $address',
                variant: DdTextVariant.label,
                color: color,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        const SizedBox(height: DdSpacing.xs),
        DdText(
          'Desde: $peer · $roleLabel',
          variant: DdTextVariant.body,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        const SizedBox(height: DdSpacing.xs),
        DdText(
          'Código para comparar: ${session.sas}',
          variant: DdTextVariant.body,
        ),
      ],
    );

    final scrollable = DdLayout.isCompact(context)
        ? ConstrainedBox(
            constraints: BoxConstraints(
              // El título y la fila fija de acciones no se desplazan.
              maxHeight: MediaQuery.sizeOf(context).height * 0.8 - 56 - 64,
            ),
            child: DdScrollArea(
              hideControlsWhenNotScrollable: true,
              buttonSize: 40,
              child: content,
            ),
          )
        : content;

    final actions = Row(
      children: [
        Expanded(
          child: DdButton(
            label: 'Rechazar',
            icon: Icons.close,
            danger: true,
            onPressed: () =>
                Navigator.of(context).pop(IncomingPairingAction.reject),
          ),
        ),
        const SizedBox(width: DdSpacing.sm),
        Expanded(
          child: DdButton(
            label: 'Revisar',
            icon: Icons.open_in_new,
            selected: true,
            onPressed: () =>
                Navigator.of(context).pop(IncomingPairingAction.review),
          ),
        ),
      ],
    );

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.all(DdSpacing.md),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: DdPanel(
          title: 'Solicitud de vinculación',
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              scrollable,
              const SizedBox(height: DdSpacing.sm),
              actions,
            ],
          ),
        ),
      ),
    );
  }
}
