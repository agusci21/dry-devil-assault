import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/widgets/dd_alert.dart';
import 'package:dry_devil/core/widgets/dd_scroll_area.dart';
import 'package:dry_devil/infrastructure/ioc_manager.dart';
import 'package:dry_devil/modules/nmap/components/nmap_panel/cubit/nmap_cubit.dart';
import 'package:dry_devil/modules/nmap/components/nmap_panel/cubit/nmap_state.dart';
import 'package:dry_devil/modules/nmap/components/nmap_panel/steps/nmap_advanced_step.dart';
import 'package:dry_devil/modules/nmap/components/nmap_panel/steps/nmap_confirm_step.dart';
import 'package:dry_devil/modules/nmap/components/nmap_panel/steps/nmap_detection_step.dart';
import 'package:dry_devil/modules/nmap/components/nmap_panel/steps/nmap_scan_step.dart';
import 'package:dry_devil/modules/nmap/components/nmap_panel/steps/nmap_target_step.dart';
import 'package:dry_devil/modules/nmap/components/nmap_panel/widgets/nmap_execution_view.dart';
import 'package:dry_devil/modules/nmap/entities/nmap_host.dart';
import 'package:dry_devil/modules/nmap/entities/nmap_scan_config.dart';

/// Nmap feature component.
///
/// A five-step wizard (target, scan, detection, advanced, confirm) followed by
/// a live execution console. Step navigation lives in the app bar; each step
/// is independently scrollable with on-screen scroll controls.
final class NmapPanel extends StatefulWidget {
  const NmapPanel({
    super.key,
    this.cubit,
    this.ownsCubit = true,
    this.onAuditVulnerabilities,
  });

  final NmapCubit? cubit;

  /// Precarga el módulo de Vulnerabilidades para un host descubierto.
  final ValueChanged<NmapHost>? onAuditVulnerabilities;

  /// Whether this component must close the cubit when disposed.
  ///
  /// The app shell owns the cubit so it can render the step controls in the
  /// app bar, and passes `false`.
  final bool ownsCubit;

  @override
  State<NmapPanel> createState() => _NmapPanelState();
}

class _NmapPanelState extends State<NmapPanel> {
  late final NmapCubit _cubit = widget.cubit ?? IoCManager.get<NmapCubit>();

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
    return BlocBuilder<NmapCubit, NmapState>(
      bloc: _cubit,
      buildWhen: (previous, current) {
        final stepChanged = previous.step != current.step;
        final configChanged = previous.config != current.config;
        final phaseChanged = previous.phase != current.phase;
        final commandChanged = previous.command != current.command;
        final validationChanged =
            previous.validationError != current.validationError;
        final rootChanged = previous.isRoot != current.isRoot;
        final privilegeChanged =
            previous.privilegeKnown != current.privilegeKnown;
        return stepChanged ||
            configChanged ||
            phaseChanged ||
            commandChanged ||
            validationChanged ||
            rootChanged ||
            privilegeChanged;
      },
      builder: (context, state) {
        if (state.phase != NmapPhase.configuring) {
          return NmapExecutionView(
            cubit: _cubit,
            onAuditVulnerabilities: widget.onAuditVulnerabilities,
          );
        }
        return DdScrollArea(
          key: ValueKey(state.step),
          buttonSize: 40,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (state.validationError != null) ...[
                DdAlert(message: state.validationError!),
                const SizedBox(height: DdSpacing.sm),
              ],
              _stepContent(state),
            ],
          ),
        );
      },
    );
  }

  Widget _stepContent(NmapState state) {
    return switch (state.step) {
      NmapStep.target => NmapTargetStep(
        config: state.config,
        onChanged: _cubit.updateConfig,
      ),
      NmapStep.scan => NmapScanStep(
        config: state.config,
        onChanged: _cubit.updateConfig,
      ),
      NmapStep.detection => NmapDetectionStep(
        config: state.config,
        onChanged: _cubit.updateConfig,
      ),
      NmapStep.advanced => NmapAdvancedStep(
        config: state.config,
        onChanged: _cubit.updateConfig,
      ),
      NmapStep.confirm => NmapConfirmStep(
        state: state,
        onStepTap: _cubit.goToStep,
        onExecute: _cubit.start,
      ),
    };
  }
}
