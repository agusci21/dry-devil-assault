// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_alert.dart';
import 'package:dry_devil/core/widgets/dd_button.dart';
import 'package:dry_devil/core/widgets/dd_panel.dart';
import 'package:dry_devil/core/widgets/dd_progress.dart';
import 'package:dry_devil/core/widgets/dd_switch.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';
import 'package:dry_devil/modules/trusted_devices/components/trusted_devices_section/cubit/trusted_devices_state.dart';
import 'package:dry_devil/modules/trusted_devices/entities/trusted_device.dart';

/// Panel de vinculación de un dispositivo de confianza.
///
/// Solo renderiza [state] y delega cada intención del operador en los
/// callbacks; no resuelve casos de uso ni accede al locator.
final class PairingPanel extends StatelessWidget {
  const PairingPanel({
    super.key,
    required this.state,
    required this.onTransport,
    required this.onLocalConfirmed,
    required this.onRemoteConfirmed,
  });

  final TrustedDevicesState state;
  final ValueChanged<TrustTransport> onTransport;
  final ValueChanged<bool> onLocalConfirmed;
  final ValueChanged<bool> onRemoteConfirmed;

  @override
  Widget build(BuildContext context) {
    return DdPanel(
      title: 'Vincular dispositivo',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          const DdText('Transporte', variant: DdTextVariant.label),
          const SizedBox(height: DdSpacing.xs),
          Row(
            children: [
              Expanded(
                child: DdButton(
                  label: 'HTTP',
                  icon: Icons.language,
                  selected: state.transport == TrustTransport.http,
                  onPressed: () => onTransport(TrustTransport.http),
                ),
              ),
              const SizedBox(width: DdSpacing.sm),
              Expanded(
                child: DdButton(
                  label: 'Bluetooth',
                  icon: Icons.bluetooth,
                  selected: state.transport == TrustTransport.bluetooth,
                  onPressed: () => onTransport(TrustTransport.bluetooth),
                ),
              ),
            ],
          ),
          const SizedBox(height: DdSpacing.md),
          const DdText('Código de confirmación', variant: DdTextVariant.label),
          const SizedBox(height: DdSpacing.xs),
          DdText(
            _groupedCode(state.code),
            variant: DdTextVariant.mono,
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: DdSpacing.xs),
          DdText(
            _shortFingerprint(state.fingerprint),
            variant: DdTextVariant.caption,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: DdSpacing.md),
          DdSwitch(
            label: 'Confirmé el código en este equipo',
            value: state.localConfirmed,
            onChanged: onLocalConfirmed,
          ),
          const SizedBox(height: DdSpacing.xs),
          DdSwitch(
            label: 'El otro equipo confirmó el código',
            value: state.remoteConfirmed,
            onChanged: onRemoteConfirmed,
          ),
          if (state.error != null) ...[
            const SizedBox(height: DdSpacing.sm),
            DdAlert(message: state.error!.message),
          ],
          if (state.busy) ...[
            const SizedBox(height: DdSpacing.sm),
            const DdProgress(label: 'Vinculando…'),
          ],
        ],
      ),
    );
  }

  /// Agrupa un código de seis dígitos como `123 456`; otro largo se muestra
  /// tal cual para no inventar separadores.
  String _groupedCode(String code) {
    if (code.length != 6) {
      return code;
    }
    return '${code.substring(0, 3)} ${code.substring(3)}';
  }

  /// Resume la huella como `primeros16…últimos4`; si es corta, la deja entera.
  String _shortFingerprint(String fingerprint) {
    if (fingerprint.length <= 20) {
      return fingerprint;
    }
    return '${fingerprint.substring(0, 16)}…'
        '${fingerprint.substring(fingerprint.length - 4)}';
  }
}
