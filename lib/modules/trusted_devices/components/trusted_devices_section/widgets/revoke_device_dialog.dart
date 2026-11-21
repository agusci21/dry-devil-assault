// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_button.dart';
import 'package:dry_devil/core/widgets/dd_panel.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';

/// Confirmación para desvincular un dispositivo de confianza.
///
/// Solo muestra [label] y delega la decisión: [onConfirm] si el operador
/// confirma, o el cierre sin cambios si cancela. [onConfirm] es responsable de
/// cerrar el diálogo con el resultado, para no apilar dos `pop`.
final class UnpairDeviceDialog extends StatelessWidget {
  const UnpairDeviceDialog({
    super.key,
    required this.label,
    required this.onConfirm,
  });

  final String label;
  final VoidCallback onConfirm;

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.all(DdSpacing.md),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: DdPanel(
          title: 'Desvincular dispositivo',
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const DdText(
                '¿Desvincular este dispositivo?',
                variant: DdTextVariant.body,
              ),
              const SizedBox(height: DdSpacing.xs),
              DdText(
                label,
                variant: DdTextVariant.body,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: DdSpacing.xs),
              const DdText(
                'Se eliminará la confianza en este equipo y se avisará al par.',
                variant: DdTextVariant.caption,
                color: AppColors.textSecondary,
              ),
              const SizedBox(height: DdSpacing.md),
              DdButton(
                label: 'Cancelar',
                onPressed: () => Navigator.of(context).pop(),
              ),
              const SizedBox(height: DdSpacing.sm),
              DdButton(
                label: 'Desvincular',
                icon: Icons.link_off,
                danger: true,
                onPressed: onConfirm,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
