import 'package:flutter/material.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_button.dart';
import 'package:dry_devil/core/widgets/dd_panel.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';

/// Aviso persistente de restauración ARP pendiente o fallida.
///
/// No decide si el reintento es posible: muestra el mensaje normalizado y, si
/// se proporciona [onRetry], ofrece la acción explícita.
final class BettercapRestoreBanner extends StatelessWidget {
  const BettercapRestoreBanner({
    super.key,
    required this.message,
    this.onRetry,
  });

  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return DdPanel(
      key: const ValueKey<String>('bettercap-restore-banner'),
      padding: const EdgeInsets.all(DdSpacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(
                Icons.warning_amber_rounded,
                color: AppColors.warning,
                size: 24,
              ),
              const SizedBox(width: DdSpacing.sm),
              Expanded(
                child: DdText(
                  message,
                  key: const ValueKey<String>('bettercap-restore-message'),
                  variant: DdTextVariant.body,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          if (onRetry != null) ...[
            const SizedBox(height: DdSpacing.sm),
            DdButton(
              key: const ValueKey<String>('bettercap-restore-retry'),
              label: 'Reintentar restauración',
              icon: Icons.refresh,
              dense: true,
              onPressed: onRetry,
            ),
          ],
        ],
      ),
    );
  }
}
