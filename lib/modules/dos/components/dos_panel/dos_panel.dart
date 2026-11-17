import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_alert.dart';
import 'package:dry_devil/core/widgets/dd_progress.dart';
import 'package:dry_devil/core/widgets/dd_scroll_area.dart';
import 'package:dry_devil/infrastructure/ioc_manager.dart';
import 'package:dry_devil/modules/dos/components/dos_panel/cubit/dos_cubit.dart';
import 'package:dry_devil/modules/dos/components/dos_panel/cubit/dos_state.dart';
import 'package:dry_devil/modules/dos/components/dos_panel/steps/dos_confirm_step.dart';
import 'package:dry_devil/modules/dos/components/dos_panel/steps/dos_family_step.dart';
import 'package:dry_devil/modules/dos/components/dos_panel/steps/dos_params_step.dart';
import 'package:dry_devil/modules/dos/components/dos_panel/steps/dos_target_step.dart';
import 'package:dry_devil/modules/dos/components/dos_panel/steps/dos_technique_step.dart';
import 'package:dry_devil/modules/dos/components/dos_panel/widgets/dos_error_message.dart';
import 'package:dry_devil/modules/dos/components/dos_panel/widgets/dos_execution_view.dart';
import 'package:dry_devil/modules/dos/entities/dos_capabilities.dart';
import 'package:dry_devil/modules/dos/entities/dos_family.dart';
import 'package:dry_devil/modules/dos/entities/dos_requirement.dart';
import 'package:dry_devil/modules/dos/entities/dos_technique_spec.dart';
import 'package:dry_devil/modules/dos/services/catalog/dos_technique_catalog.dart';

/// DoS feature component: a touch-first wizard plus the live execution view.
///
/// Navigation is intentionally minimal because choosing a family or a technique
/// advances the wizard. Back, next/continue and the start/stop actions live in
/// the shell app bar; the panel body only holds the step content.
final class DosPanel extends StatefulWidget {
  const DosPanel({super.key, this.cubit, this.catalog, this.ownsCubit = true});

  final DosCubit? cubit;

  /// Optional catalog override; the const catalog is dependency-free, so the
  /// panel works even before the composition root registers it.
  final DosTechniqueCatalog? catalog;

  /// Whether this component must close the cubit when disposed.
  final bool ownsCubit;

  @override
  State<DosPanel> createState() => _DosPanelState();
}

class _DosPanelState extends State<DosPanel> {
  late final DosCubit _cubit = widget.cubit ?? IoCManager.get<DosCubit>();
  late final DosTechniqueCatalog _catalog =
      widget.catalog ?? const DosTechniqueCatalog();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _cubit.initialize();
    });
  }

  @override
  void dispose() {
    if (widget.ownsCubit) _cubit.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<DosCubit, DosState>(
      bloc: _cubit,
      buildWhen: (previous, current) =>
          previous.phase != current.phase ||
          previous.capabilities != current.capabilities ||
          previous.family != current.family ||
          previous.technique != current.technique ||
          previous.target != current.target ||
          _paramsChanged(previous.params, current.params) ||
          previous.logs.length != current.logs.length ||
          previous.elapsedSeconds != current.elapsedSeconds ||
          previous.error != current.error ||
          previous.outcome != current.outcome ||
          previous.exitCode != current.exitCode ||
          previous.history.length != current.history.length ||
          previous.isStarting != current.isStarting ||
          previous.isStopping != current.isStopping,
      builder: (context, state) => _content(state),
    );
  }

  Widget _content(DosState state) {
    return switch (state.phase) {
      DosPhase.loadingCapabilities => const DdProgress(
        label: 'Comprobando capacidades…',
      ),
      DosPhase.failed => Padding(
        padding: const EdgeInsets.all(DdSpacing.sm),
        child: DdAlert(message: dosErrorMessage(state.error)),
      ),
      DosPhase.running || DosPhase.finished => DosExecutionView(cubit: _cubit),
      DosPhase.selectingFamily ||
      DosPhase.selectingTechnique ||
      DosPhase.configuringTarget ||
      DosPhase.configuringParams ||
      DosPhase.confirming => _wizard(state),
    };
  }

  Widget _wizard(DosState state) {
    // The confirmation step owns its scroll area; the start action lives in
    // the shell app bar.
    if (state.phase == DosPhase.confirming) {
      return _step(state);
    }
    final showError = state.error != null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: DdScrollArea(
            key: ValueKey(state.phase),
            buttonSize: 40,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (showError) ...[
                  DdAlert(message: dosErrorMessage(state.error)),
                  const SizedBox(height: DdSpacing.sm),
                ],
                _step(state),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _step(DosState state) {
    return switch (state.phase) {
      DosPhase.selectingFamily => DosFamilyStep(
        selected: state.family,
        onSelected: _cubit.selectFamily,
        availabilityFor: _catalog.familyAvailability,
      ),
      DosPhase.selectingTechnique => DosTechniqueStep(
        catalog: _catalog,
        capabilities: state.capabilities,
        family: state.family,
        selectedTechniqueId: state.technique?.id,
        onSelected: _cubit.selectTechnique,
      ),
      DosPhase.configuringTarget =>
        state.technique == null
            ? const DdAlert(
                message: 'Elige una técnica para configurar el objetivo.',
              )
            : DosTargetStep(
                spec: state.technique!,
                capabilities: state.capabilities,
                target: state.target,
                params: state.params,
                onTargetChanged: _cubit.updateTarget,
                onParamChanged: _cubit.updateParam,
              ),
      DosPhase.configuringParams =>
        state.technique == null
            ? const DdAlert(
                message: 'Elige una técnica para configurar los parámetros.',
              )
            : DosParamsStep(
                spec: state.technique!,
                params: state.params,
                interfaceOptions: _interfaceOptions(
                  state.capabilities,
                  state.technique!,
                ),
                onChanged: _cubit.updateParam,
              ),
      DosPhase.confirming => DosConfirmStep(state: state),
      _ => const SizedBox.shrink(),
    };
  }
}

List<String> _interfaceOptions(
  DosCapabilities? capabilities,
  DosTechniqueSpec spec,
) {
  if (capabilities == null) return const [];
  if (spec.family == DosFamily.wireless) {
    return capabilities.wirelessInterfaceOptions;
  }
  return spec.requires(DosRequirement.monitorMode)
      ? capabilities.monitorInterfaces
      : capabilities.interfaces;
}

bool _paramsChanged(
  Map<String, Object?> previous,
  Map<String, Object?> current,
) {
  if (previous.length != current.length) return true;
  for (final entry in previous.entries) {
    if (!current.containsKey(entry.key) || current[entry.key] != entry.value) {
      return true;
    }
  }
  return false;
}
