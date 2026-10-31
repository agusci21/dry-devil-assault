import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_alert.dart';
import 'package:dry_devil/core/widgets/dd_button.dart';
import 'package:dry_devil/core/widgets/dd_text.dart';
import 'package:dry_devil/modules/bettercap/components/bettercap_panel/cubit/bettercap_cubit.dart';
import 'package:dry_devil/modules/bettercap/components/bettercap_panel/cubit/bettercap_state.dart';
import 'package:dry_devil/modules/bettercap/components/bettercap_panel/views/steps/environment_step.dart';
import 'package:dry_devil/modules/bettercap/components/bettercap_panel/views/steps/parameters_step.dart';
import 'package:dry_devil/modules/bettercap/components/bettercap_panel/views/steps/review_step.dart';
import 'package:dry_devil/modules/bettercap/components/bettercap_panel/views/steps/targets_step.dart';
import 'package:dry_devil/modules/bettercap/components/bettercap_panel/views/steps/techniques_step.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_constants.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_engine_phase.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_exception_texts.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_parameters.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_technique.dart';

/// Asistente de plan de 5 pasos del módulo Bettercap.
///
/// Mantiene la navegación y el encabezado; cada paso aporta su propio contenido
/// dentro de un único [DdScrollArea]. Al entrar o salir de la revisión congela
/// el plan con [BettercapCubit.validatePlan] para mostrar los comandos exactos.
final class BettercapPlanWizardView extends StatefulWidget {
  const BettercapPlanWizardView({
    super.key,
    required this.cubit,
    this.onOpenHosts,
    this.onExecution,
  });

  final BettercapCubit cubit;

  /// Navega a la vista Hosts desde el paso de objetivos.
  final VoidCallback? onOpenHosts;

  /// Se invoca cuando el plan pasa a ejecutándose.
  final VoidCallback? onExecution;

  @override
  State<BettercapPlanWizardView> createState() =>
      _BettercapPlanWizardViewState();
}

class _BettercapPlanWizardViewState extends State<BettercapPlanWizardView> {
  static const List<String> _stepNames = [
    'Entorno',
    'Objetivos',
    'Técnicas',
    'Parámetros',
    'Revisión',
  ];

  static const int _reviewStep = BettercapState.planSteps - 1;

  late int _lastStep;
  late BettercapPlanPhase _lastPhase;

  @override
  void initState() {
    super.initState();
    final state = widget.cubit.state;
    _lastStep = state.planStep;
    _lastPhase = state.planPhase;
    if (_lastStep == _reviewStep) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(widget.cubit.validatePlan());
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<BettercapCubit, BettercapState>(
      bloc: widget.cubit,
      listenWhen: (previous, current) =>
          previous.planStep != current.planStep ||
          previous.planPhase != current.planPhase,
      listener: (context, state) {
        final previousStep = _lastStep;
        if (state.planStep != previousStep) {
          _lastStep = state.planStep;
          if (state.planStep == _reviewStep || previousStep == _reviewStep) {
            unawaited(widget.cubit.validatePlan());
          }
        }
        if (state.planPhase == BettercapPlanPhase.running &&
            _lastPhase != BettercapPlanPhase.running) {
          widget.onExecution?.call();
        }
        _lastPhase = state.planPhase;
      },
      builder: (context, state) {
        final step = state.planStep;
        final errors = state.validationErrors;

        return Container(
          key: const ValueKey<String>('bettercap-view-plan'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _Header(
                step: step,
                stepName: _stepNames[step],
                onSelectStep: widget.cubit.setPlanStep,
              ),
              const SizedBox(height: DdSpacing.xs),
              Expanded(child: _buildStep(step)),
              if (errors.isNotEmpty) ...[
                const SizedBox(height: DdSpacing.xs),
                DdAlert(
                  key: const ValueKey<String>('bettercap-plan-errors'),
                  message: [
                    for (final error in errors)
                      BettercapExceptionTexts.textForError(error),
                  ].join(' · '),
                ),
              ],
              const SizedBox(height: DdSpacing.xs),
              _Navigation(
                canGoBack: state.canGoBack,
                canGoNext: step < _reviewStep && _stepIsComplete(step, state),
                onBack: widget.cubit.previousPlanStep,
                onNext: widget.cubit.nextPlanStep,
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildStep(int step) {
    return switch (step) {
      0 => BettercapEnvironmentStep(cubit: widget.cubit),
      1 => BettercapTargetsStep(
        cubit: widget.cubit,
        onOpenHosts: widget.onOpenHosts,
      ),
      2 => BettercapTechniquesStep(cubit: widget.cubit),
      3 => BettercapParametersStep(cubit: widget.cubit),
      _ => BettercapReviewStep(cubit: widget.cubit),
    };
  }

  /// Indica si el paso actual permite avanzar.
  bool _stepIsComplete(int step, BettercapState state) {
    switch (step) {
      case 0:
        final interfaceName = state.effectiveInterface;
        return interfaceName != null &&
            interfaceName.trim().isNotEmpty &&
            state.isEngineReady;
      case 1:
        final count = state.targetCount;
        return count >= 1 && count <= BettercapConstants.maxTargets;
      case 2:
        return state.draft.techniques.isNotEmpty;
      case 3:
        return _parametersAreValid(state);
      default:
        return false;
    }
  }

  /// Valida localmente los parámetros que bloquean el paso 4.
  bool _parametersAreValid(BettercapState state) {
    final draft = state.draft;
    if (draft.durationMinutes < BettercapConstants.minPlanMinutes ||
        draft.durationMinutes > BettercapConstants.maxPlanMinutes) {
      return false;
    }
    final techniques = draft.techniques;
    if (techniques.contains(BettercapTechnique.dnsSpoof)) {
      final domains = draft.dns.domains;
      if (domains.isEmpty ||
          domains.length > DnsDomainPresets.values.length ||
          domains.any((domain) => !DnsDomainPresets.isAllowed(domain))) {
        return false;
      }
    }
    final http = techniques.contains(BettercapTechnique.httpProxy);
    final https = techniques.contains(BettercapTechnique.httpsProxy);
    if (http && !ProxyOptions.httpPorts.contains(draft.http.port)) return false;
    if (https && !ProxyOptions.httpsPorts.contains(draft.https.port)) {
      return false;
    }
    if (http && https && draft.http.port == draft.https.port) return false;
    return true;
  }
}

/// Cabecera con el paso actual y el selector directo de pasos.
class _Header extends StatelessWidget {
  const _Header({
    required this.step,
    required this.stepName,
    required this.onSelectStep,
  });

  final int step;
  final String stepName;
  final ValueChanged<int> onSelectStep;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            const Expanded(
              child: DdText(
                'Plan',
                variant: DdTextVariant.heading,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            DdText(
              'Paso ${step + 1}/${BettercapState.planSteps}',
              variant: DdTextVariant.label,
              color: AppColors.primary,
              maxLines: 1,
            ),
          ],
        ),
        const SizedBox(height: DdSpacing.xs),
        Row(
          children: [
            for (var index = 0; index < BettercapState.planSteps; index++) ...[
              if (index > 0) const SizedBox(width: DdSpacing.xs),
              Expanded(
                child: DdButton(
                  key: ValueKey<String>('bettercap-plan-step-$index'),
                  label: '${index + 1}',
                  dense: true,
                  selected: index == step,
                  onPressed: index == step ? null : () => onSelectStep(index),
                ),
              ),
            ],
          ],
        ),
        DdText(
          stepName,
          key: const ValueKey<String>('bettercap-plan-step-name'),
          variant: DdTextVariant.caption,
          color: AppColors.textSecondary,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ],
    );
  }
}

/// Botones Atrás/Siguiente del asistente.
class _Navigation extends StatelessWidget {
  const _Navigation({
    required this.canGoBack,
    required this.canGoNext,
    required this.onBack,
    required this.onNext,
  });

  final bool canGoBack;
  final bool canGoNext;
  final VoidCallback onBack;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: DdButton(
            key: const ValueKey<String>('bettercap-plan-back'),
            label: 'Atrás',
            icon: Icons.chevron_left,
            dense: true,
            onPressed: canGoBack ? onBack : null,
          ),
        ),
        const SizedBox(width: DdSpacing.xs),
        Expanded(
          child: DdButton(
            key: const ValueKey<String>('bettercap-plan-next'),
            label: 'Siguiente',
            icon: Icons.chevron_right,
            dense: true,
            selected: canGoNext,
            onPressed: canGoNext ? onNext : null,
          ),
        ),
      ],
    );
  }
}
