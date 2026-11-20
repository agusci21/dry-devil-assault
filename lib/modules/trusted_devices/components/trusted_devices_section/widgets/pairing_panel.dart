// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/formatters/format.dart';
import 'package:dry_devil/core/widgets/dd_info_row.dart';
import 'package:dry_devil/core/widgets/dd_panel.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';
import 'package:dry_devil/modules/trusted_devices/entities/pairing_session.dart';
import 'package:dry_devil/modules/trusted_devices/entities/public_identity.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_protocol/pairing_domains.dart';
import 'package:dry_devil/modules/trusted_devices/services/pairing_protocol/pairing_role.dart';

/// Panel de una sesión de pareo.
///
/// Muestra el código SAS que el operador compara en ambos equipos, las
/// identidades y la fase. Las acciones viven en el app bar: este panel no
/// dibuja switches ni botones.
final class PairingPanel extends StatelessWidget {
  const PairingPanel({super.key, required this.session, this.identity});

  final PairingSessionView session;
  final PublicIdentity? identity;

  @override
  Widget build(BuildContext context) {
    final localId = identity?.deviceId ?? session.localDeviceId;
    final localFingerprint = identity?.fingerprint ?? session.localFingerprint;

    return DdPanel(
      title: _title,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          const DdText(
            'Compará el código en ambos dispositivos',
            variant: DdTextVariant.caption,
            color: AppColors.textSecondary,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: DdSpacing.xs),
          DdText(
            _groupedSas(session.sas),
            variant: DdTextVariant.title,
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: DdSpacing.xs),
          DdInfoRow(label: 'GUID local', value: localId, mono: true),
          DdInfoRow(
            label: 'GUID del par',
            value: session.peerDeviceId,
            mono: true,
          ),
          DdInfoRow(
            label: 'Huella local',
            value: _shortFingerprint(localFingerprint),
            mono: true,
          ),
          DdInfoRow(
            label: 'Huella del par',
            value: _shortFingerprint(session.peerFingerprint),
            mono: true,
          ),
          DdInfoRow(
            label: 'Transporte',
            value: session.transport == PairingTransport.http
                ? 'HTTP'
                : 'Bluetooth',
          ),
          DdInfoRow(label: 'Estado', value: _phaseLabel),
          DdInfoRow(
            label: 'Vence',
            value: Format.compactDateTime(session.expiresAt),
          ),
          if (session.lastError != null) ...[
            const SizedBox(height: DdSpacing.xs),
            DdText(
              session.lastError!,
              variant: DdTextVariant.caption,
              color: AppColors.danger,
            ),
          ],
        ],
      ),
    );
  }

  String get _title {
    if (session.phase == PairingPhase.confirmed) {
      return 'Vinculado';
    }
    if (session.phase.isTerminal) {
      return 'Pareo finalizado';
    }
    return session.role == PairingRole.responder
        ? 'Solicitud de pareo'
        : 'Pareo en curso';
  }

  String get _phaseLabel => switch (session.phase) {
    PairingPhase.requested => 'Esperando datos del par',
    PairingPhase.awaitingLocalConfirm => 'Esperando tu confirmación',
    PairingPhase.awaitingRemoteConfirm => 'Esperando al par',
    PairingPhase.confirmed => 'Confirmado',
    PairingPhase.rejected => 'Rechazado',
    PairingPhase.cancelled => 'Cancelado',
    PairingPhase.expired => 'Expirado',
    PairingPhase.failed => 'Error',
  };

  /// Agrupa un código de seis dígitos como `123 456`.
  String _groupedSas(String sas) {
    if (sas.length != 6) {
      return sas;
    }
    return '${sas.substring(0, 3)} ${sas.substring(3)}';
  }

  /// Resume la huella como `primeros16…últimos4`.
  String _shortFingerprint(String fingerprint) {
    if (fingerprint.length <= 20) {
      return fingerprint;
    }
    return '${fingerprint.substring(0, 16)}…'
        '${fingerprint.substring(fingerprint.length - 4)}';
  }
}
