import 'package:flutter/material.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_button.dart';
import 'package:dry_devil/core/widgets/dd_panel.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';

/// Warning/error box with an optional retry action.
final class DdAlert extends StatelessWidget {
  const DdAlert({super.key, required this.message, this.onRetry});

  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final compact = DdLayout.isCompact(context);
    final messageRow = Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        const Icon(
          Icons.warning_amber_rounded,
          color: AppColors.warning,
          size: 28,
        ),
        const SizedBox(width: DdSpacing.sm + 4),
        Expanded(child: DdText(message, variant: DdTextVariant.body)),
      ],
    );

    if (compact) {
      return DdPanel(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            messageRow,
            if (onRetry != null) ...[
              const SizedBox(height: DdSpacing.sm),
              DdButton(label: 'Reintentar', onPressed: onRetry, dense: true),
            ],
          ],
        ),
      );
    }

    return DdPanel(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(child: messageRow),
          if (onRetry != null) ...[
            const SizedBox(width: DdSpacing.md),
            SizedBox(
              width: 132,
              child: DdButton(
                label: 'Reintentar',
                onPressed: onRetry,
                dense: true,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
