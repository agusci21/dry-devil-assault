import 'package:flutter/material.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_alert.dart';
import 'package:dry_devil/core/widgets/dd_button.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';

/// Confirmación explícita de autorización antes de ejecutar un exploit.
///
/// El botón permanece siempre visible: la autorización se resetea desde el
/// cubit al cambiar el objetivo o el candidato.
final class VulnAuthorizationGate extends StatelessWidget {
  const VulnAuthorizationGate({
    super.key,
    required this.confirmed,
    required this.onChanged,
    this.enabled = true,
  });

  final bool confirmed;
  final ValueChanged<bool> onChanged;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DdAlert(
          message: confirmed
              ? 'Autorización confirmada para este objetivo y candidato. '
                    'Se reinicia si cambiás alguno de los dos.'
              : 'Confirmá que tenés autorización escrita para auditar este '
                    'objetivo. Sin esta confirmación no se puede ejecutar nada.',
        ),
        const SizedBox(height: DdSpacing.sm),
        DdButton(
          key: const ValueKey<String>('vuln-authorization-button'),
          label: 'Confirmo autorización',
          icon: confirmed ? Icons.verified : Icons.verified_user_outlined,
          selected: confirmed,
          onPressed: enabled ? () => onChanged(!confirmed) : null,
        ),
        const SizedBox(height: DdSpacing.xs),
        DdText(
          confirmed ? 'Autorización confirmada.' : 'Autorización pendiente.',
          variant: DdTextVariant.caption,
          color: confirmed ? AppColors.success : AppColors.warning,
        ),
      ],
    );
  }
}
