import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:dry_devil/core/widgets/dd_scroll_area.dart';
import 'package:dry_devil/infrastructure/ioc_manager.dart';
import 'package:dry_devil/modules/vulnerabilities/components/vulnerabilities_panel/cubit/vulnerabilities_cubit.dart';
import 'package:dry_devil/modules/vulnerabilities/components/vulnerabilities_panel/cubit/vulnerabilities_state.dart';
import 'package:dry_devil/modules/vulnerabilities/components/vulnerabilities_panel/steps/vuln_detection_step.dart';
import 'package:dry_devil/modules/vulnerabilities/components/vulnerabilities_panel/steps/vuln_exploit_step.dart';

/// Componente de la feature Vulnerabilidades.
///
/// Asistente de dos pasos (detección y explotación). La navegación entre pasos
/// vive en el app bar del shell, igual que en Nmap; cada paso vive dentro de un
/// único [DdScrollArea].
final class VulnerabilitiesPanel extends StatefulWidget {
  const VulnerabilitiesPanel({super.key, this.cubit, this.ownsCubit = true});

  /// Cubit inyectado por tests o por el shell. Si es `null`, el componente lo
  /// resuelve del locator y pasa a ser su dueño.
  final VulnerabilitiesCubit? cubit;

  /// Whether this component must close the cubit when disposed.
  ///
  /// The app shell owns the cubit so it can render the step controls in the
  /// app bar, and passes `false`.
  final bool ownsCubit;

  @override
  State<VulnerabilitiesPanel> createState() => _VulnerabilitiesPanelState();
}

class _VulnerabilitiesPanelState extends State<VulnerabilitiesPanel> {
  late final VulnerabilitiesCubit _cubit =
      widget.cubit ?? IoCManager.get<VulnerabilitiesCubit>();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_cubit.init());
    });
  }

  @override
  void dispose() {
    if (widget.ownsCubit) _cubit.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<VulnerabilitiesCubit, VulnerabilitiesState>(
      bloc: _cubit,
      buildWhen: _shouldBuild,
      builder: (context, state) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: DdScrollArea(
                key: ValueKey<VulnerabilitiesStep>(state.step),
                buttonSize: 40,
                child: _stepContent(state),
              ),
            ),
          ],
        );
      },
    );
  }

  bool _shouldBuild(
    VulnerabilitiesState previous,
    VulnerabilitiesState current,
  ) {
    return previous.step != current.step ||
        previous.phase != current.phase ||
        previous.detectionTools != current.detectionTools ||
        previous.exploitTools != current.exploitTools ||
        previous.selectedDetectionTool != current.selectedDetectionTool ||
        previous.selectedExploitTool != current.selectedExploitTool ||
        previous.target != current.target ||
        previous.findings != current.findings ||
        previous.selectedFinding != current.selectedFinding ||
        previous.candidates != current.candidates ||
        previous.selectedCandidate != current.selectedCandidate ||
        previous.authorizationConfirmed != current.authorizationConfirmed ||
        previous.discoveringExploits != current.discoveringExploits ||
        previous.logLines != current.logLines ||
        previous.message != current.message ||
        previous.historySaved != current.historySaved ||
        previous.lhost != current.lhost ||
        previous.lport != current.lport ||
        previous.detectionPlan != current.detectionPlan ||
        previous.detectionSteps != current.detectionSteps ||
        previous.activeDetectionStepIndex != current.activeDetectionStepIndex ||
        previous.scanPortsText != current.scanPortsText ||
        previous.webPortsText != current.webPortsText ||
        previous.probeHttps != current.probeHttps ||
        previous.webPages != current.webPages ||
        previous.openPorts != current.openPorts ||
        previous.seed != current.seed ||
        previous.profile != current.profile ||
        previous.deepScan != current.deepScan;
  }

  Widget _stepContent(VulnerabilitiesState state) {
    return switch (state.step) {
      VulnerabilitiesStep.detection => VulnDetectionStep(
        state: state,
        onToolToggled: _cubit.toggleDetectionTool,
        onMoveTool: _cubit.moveDetectionTool,
        onScanPortsChanged: _cubit.setScanPorts,
        onWebPortsChanged: _cubit.setWebPorts,
        onProbeHttpsChanged: _cubit.setProbeHttps,
        onResetPlan: _cubit.resetDetectionPlan,
        onProfileSelected: _cubit.applyProfile,
        onTargetChanged: _cubit.setTarget,
        onStart: _cubit.startDetection,
        onCancel: _cubit.stopDetection,
        onFindingSelected: _cubit.openFinding,
        onStepSelected: _cubit.selectDetectionStep,
      ),
      VulnerabilitiesStep.exploit => VulnExploitStep(
        state: state,
        onCandidateSelected: _cubit.selectCandidate,
        onExploitToolSelected: _cubit.selectExploitTool,
        onAuthorizationChanged: _cubit.setAuthorizationConfirmed,
        onLhostChanged: _cubit.setLhost,
        onLportChanged: _cubit.setLport,
        onRun: _cubit.runExploit,
        onCancel: _cubit.stopExploit,
        onGoDetection: () => _cubit.goToStep(VulnerabilitiesStep.detection),
      ),
    };
  }
}
