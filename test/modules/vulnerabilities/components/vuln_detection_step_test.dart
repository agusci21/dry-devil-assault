import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/modules/vulnerabilities/components/vulnerabilities_panel/cubit/vulnerabilities_state.dart';
import 'package:dry_devil/modules/vulnerabilities/components/vulnerabilities_panel/steps/vuln_detection_step.dart';
import 'package:dry_devil/modules/vulnerabilities/entities/vuln_scan_profile.dart';
import 'package:dry_devil/modules/vulnerabilities/entities/vuln_tool.dart';

import '../../../test_helpers.dart';

void main() {
  testWidgets('muestra el plan configurable y las opciones', (tester) async {
    setViewport(tester, const Size(1024, 768));
    final state = const VulnerabilitiesState.initial().copyWith(
      detectionTools: const [
        VulnToolStatus(
          id: 'naabu',
          label: 'Naabu',
          state: VulnToolState.available,
        ),
        VulnToolStatus(
          id: 'webProbe',
          label: 'Descubrir webs',
          state: VulnToolState.available,
        ),
        VulnToolStatus(
          id: 'nuclei',
          label: 'Nuclei',
          state: VulnToolState.available,
        ),
      ],
      detectionPlan: const [
        VulnDetectionTool.naabu,
        VulnDetectionTool.webProbe,
        VulnDetectionTool.nuclei,
      ],
    );

    VulnScanProfile? selectedProfile;

    await tester.pumpWidget(
      wrap(
        SingleChildScrollView(
          child: VulnDetectionStep(
            state: state,
            onToolToggled: (_) {},
            onMoveTool: (_, _) {},
            onScanPortsChanged: (_) {},
            onWebPortsChanged: (_) {},
            onProbeHttpsChanged: (_) {},
            onResetPlan: () {},
            onProfileSelected: (profile) => selectedProfile = profile,
            onTargetChanged: (_) {},
            onStart: () {},
            onCancel: () {},
            onFindingSelected: (_) {},
            onStepSelected: (_) {},
          ),
        ),
      ),
    );

    expect(find.text('Perfil de auditoría'), findsOneWidget);
    expect(find.text('Plan de detección'), findsOneWidget);
    expect(find.text('Naabu'), findsWidgets);
    expect(find.text('Descubrir webs'), findsWidgets);
    expect(find.text('Escanear plan'), findsOneWidget);

    await tester.ensureVisible(find.text('Profundo'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Profundo'));
    expect(selectedProfile, VulnScanProfile.deep);
  });
}
