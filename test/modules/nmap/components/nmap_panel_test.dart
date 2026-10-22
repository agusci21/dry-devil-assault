import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/modules/nmap/components/nmap_panel/cubit/nmap_cubit.dart';
import 'package:dry_devil/modules/nmap/components/nmap_panel/nmap_panel.dart';
import 'package:dry_devil/modules/nmap/components/nmap_panel/widgets/nmap_execution_view.dart';
import 'package:dry_devil/modules/nmap/entities/nmap_scan_config.dart';
import 'package:dry_devil/modules/nmap/services/command_builder/nmap_command_builder.dart';
import 'package:dry_devil/modules/nmap/services/report_parser/nmap_report_parser.dart';

import '../../../test_helpers.dart';
import '../nmap_test_helpers.dart';

Widget _wrap(NmapCubit cubit) {
  return MaterialApp(
    theme: AppTheme.dark(),
    home: Scaffold(
      body: Padding(
        padding: const EdgeInsets.all(DdSpacing.sm),
        child: NmapPanel(cubit: cubit),
      ),
    ),
  );
}

NmapCubit _cubit({FakeNmapService? service}) {
  return NmapCubit(
    service: service ?? FakeNmapService(),
    builder: const NmapCommandBuilder(),
    reportParser: const NmapReportParser(),
    historyService: FakeNmapHistoryService(),
  );
}

Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 250));
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await _settle(tester);
  await tester.tap(finder);
  await _settle(tester);
}

void main() {
  testWidgets('navigates the wizard, edits the token and executes', (
    tester,
  ) async {
    setViewport(tester, const Size(480, 320));
    final cubit = _cubit();
    await tester.pumpWidget(_wrap(cubit));
    await _settle(tester);

    expect(find.text('Objetivo del escaneo'), findsOneWidget);
    expect(find.text('192.168.54.0/24'), findsWidgets);

    cubit.nextStep();
    await _settle(tester);
    expect(find.text('Técnica de escaneo'), findsOneWidget);

    cubit.nextStep();
    await _settle(tester);
    expect(find.text('Detección'), findsOneWidget);

    cubit.nextStep();
    await _settle(tester);
    expect(find.text('Timing'), findsOneWidget);

    cubit.goToStep(NmapStep.confirm);
    await _settle(tester);
    expect(find.text('Comando a ejecutar'), findsOneWidget);
    expect(find.text('192.168.54.0/24'), findsOneWidget);

    await _tap(tester, find.text('192.168.54.0/24'));
    expect(find.text('Objetivo del escaneo'), findsOneWidget);

    cubit.goToStep(NmapStep.confirm);
    await _settle(tester);
    await _tap(tester, find.text('Ejecutar escaneo'));
    expect(find.byType(NmapExecutionView), findsOneWidget);
  });

  testWidgets('disposing the panel closes its cubit', (tester) async {
    setViewport(tester, const Size(480, 320));
    final cubit = _cubit();
    await tester.pumpWidget(_wrap(cubit));
    await _settle(tester);

    await tester.pumpWidget(const SizedBox.shrink());
    await _settle(tester);

    expect(cubit.isClosed, isTrue);
  });

  testWidgets('shows an invalid configuration alert', (tester) async {
    setViewport(tester, const Size(480, 320));
    final cubit = _cubit();
    await tester.pumpWidget(_wrap(cubit));
    await _settle(tester);

    cubit.updateConfig(const NmapScanConfig(targets: ''));
    await _settle(tester);

    expect(
      find.text('Introduce al menos un objetivo (IP, CIDR, rango o nombre).'),
      findsOneWidget,
    );
  });
}
