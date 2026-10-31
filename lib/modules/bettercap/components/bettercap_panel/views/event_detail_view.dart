import 'package:flutter/material.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_icon_button.dart';
import 'package:dry_devil/core/widgets/dd_info_row.dart';
import 'package:dry_devil/core/widgets/dd_scroll_area.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';
import 'package:dry_devil/modules/bettercap/components/bettercap_panel/cubit/bettercap_cubit.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_event.dart';

/// Detalle de un evento crudo.
///
/// El JSON completo (hasta 4096 caracteres) vive en un único [DdScrollArea] para
/// que la LCD de 480x320 pueda recorrerlo con gesto o con los botones laterales.
final class BettercapEventDetailView extends StatelessWidget {
  const BettercapEventDetailView({
    super.key,
    required this.cubit,
    required this.event,
    required this.onBack,
  });

  final BettercapCubit cubit;
  final BettercapEvent event;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: ValueKey<String>('bettercap-event-detail-${event.seq}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              DdIconButton(
                key: const ValueKey<String>('bettercap-event-detail-back'),
                icon: Icons.arrow_back,
                size: 40,
                onPressed: onBack,
              ),
              const SizedBox(width: DdSpacing.sm),
              Expanded(
                child: DdText(
                  'Evento #${event.seq}',
                  variant: DdTextVariant.body,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: DdSpacing.sm),
          Expanded(
            child: DdScrollArea(
              key: const ValueKey<String>('bettercap-event-detail-scroll'),
              buttonSize: 40,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  DdInfoRow(
                    label: 'Secuencia',
                    value: '${event.seq}',
                    mono: true,
                  ),
                  DdInfoRow(label: 'Tag', value: event.displayTag, mono: true),
                  DdInfoRow(label: 'Hora', value: event.timeLabel, mono: true),
                  DdInfoRow(
                    label: 'Truncado',
                    value: event.truncated ? 'Sí' : 'No',
                  ),
                  DdInfoRow(
                    label: 'Malformado',
                    value: event.malformed ? 'Sí' : 'No',
                  ),
                  if (event.malformed) ...[
                    const SizedBox(height: DdSpacing.xs),
                    const DdText(
                      'Evento no JSON: se muestra el crudo tal cual se recibió',
                      variant: DdTextVariant.caption,
                      color: AppColors.warning,
                    ),
                  ],
                  if (event.truncated) ...[
                    const SizedBox(height: DdSpacing.xs),
                    const DdText(
                      'JSON recortado al tope de detalle (4096 caracteres)',
                      variant: DdTextVariant.caption,
                      color: AppColors.warning,
                    ),
                  ],
                  const SizedBox(height: DdSpacing.sm),
                  DdText('JSON', variant: DdTextVariant.heading, maxLines: 1),
                  const SizedBox(height: DdSpacing.xs),
                  DdText(
                    event.detailRaw,
                    key: const ValueKey<String>('bettercap-event-detail-json'),
                    variant: DdTextVariant.mono,
                    color: AppColors.textPrimary,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
