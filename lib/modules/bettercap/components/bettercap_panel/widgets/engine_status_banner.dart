import 'package:flutter/material.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_panel.dart';
import 'package:dry_devil/core/widgets/dd_status_indicator.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_engine_phase.dart';

/// Banner compacto con el estado del motor, su versión e interfaz.
///
/// Es reutilizable por la vista Sesión y por cualquier resumen del panel. No
/// toma decisiones de negocio: solo traduce [phase] a una etiqueta y un color.
final class BettercapEngineStatusBanner extends StatelessWidget {
  const BettercapEngineStatusBanner({
    super.key,
    required this.phase,
    this.version,
    this.interfaceName,
    this.detail,
  });

  final BettercapEnginePhase phase;

  /// Versión detectada de Bettercap (`2.32.0`), si se conoce.
  final String? version;

  /// Interfaz efectiva del motor, si se conoce.
  final String? interfaceName;

  /// Texto adicional normalizado (por ejemplo, el error de arranque).
  final String? detail;

  @override
  Widget build(BuildContext context) {
    return DdPanel(
      key: const ValueKey<String>('bettercap-engine-status-banner'),
      padding: const EdgeInsets.all(DdSpacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: DdStatusIndicator(
                  key: const ValueKey<String>('bettercap-engine-status'),
                  color: _phaseColor(phase),
                  label: _phaseLabel(phase),
                ),
              ),
              if (version != null)
                DdText(
                  'bettercap $version',
                  key: const ValueKey<String>('bettercap-engine-version'),
                  variant: DdTextVariant.mono,
                  color: AppColors.textSecondary,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
            ],
          ),
          if (interfaceName != null) ...[
            const SizedBox(height: DdSpacing.xs),
            DdText(
              'Interfaz $interfaceName',
              key: const ValueKey<String>('bettercap-engine-interface'),
              variant: DdTextVariant.caption,
              color: AppColors.textSecondary,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
          if (detail != null) ...[
            const SizedBox(height: DdSpacing.xs),
            DdText(
              detail!,
              key: const ValueKey<String>('bettercap-engine-detail'),
              variant: DdTextVariant.caption,
              color: _phaseColor(phase),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ],
      ),
    );
  }
}

/// Etiqueta visible del estado del motor.
String _phaseLabel(BettercapEnginePhase phase) {
  return switch (phase) {
    BettercapEnginePhase.missing => 'Motor ausente',
    BettercapEnginePhase.orphan => 'Motor huérfano',
    BettercapEnginePhase.stopped => 'Motor detenido',
    BettercapEnginePhase.starting => 'Motor iniciando',
    BettercapEnginePhase.ready => 'Motor listo',
    BettercapEnginePhase.running => 'Motor en ejecución',
    BettercapEnginePhase.stopping => 'Motor deteniendo',
    BettercapEnginePhase.failed => 'Motor en error',
    BettercapEnginePhase.degraded => 'Motor degradado',
  };
}

/// Color del indicador según el estado del motor.
Color _phaseColor(BettercapEnginePhase phase) {
  return switch (phase) {
    BettercapEnginePhase.missing ||
    BettercapEnginePhase.failed => AppColors.danger,
    BettercapEnginePhase.orphan ||
    BettercapEnginePhase.starting ||
    BettercapEnginePhase.stopping ||
    BettercapEnginePhase.degraded => AppColors.warning,
    BettercapEnginePhase.stopped => AppColors.textSecondary,
    BettercapEnginePhase.ready ||
    BettercapEnginePhase.running => AppColors.primary,
  };
}
