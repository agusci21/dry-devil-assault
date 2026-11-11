import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/software/components/software_requirements_panel/cubit/software_requirements_cubit.dart';
import 'package:dry_devil/modules/software/components/software_requirements_panel/cubit/software_requirements_state.dart';
import 'package:dry_devil/core/entities/router_audit_tool.dart';
import 'package:dry_devil/modules/software/components/software_requirements_panel/software_requirements_panel.dart';
import 'package:dry_devil/modules/software/entities/audit_tool.dart';
import 'package:dry_devil/modules/software/entities/router_optional_software.dart';
import 'package:dry_devil/modules/software/entities/software_tool.dart';
import 'package:dry_devil/modules/software/services/software/input_output/check_software/check_software_output.dart';
import 'package:dry_devil/modules/software/services/software/input_output/install_audit_tools/install_audit_tools_output.dart';
import 'package:dry_devil/modules/software/services/software/input_output/install_software/install_software_output.dart';

import '../../../test_helpers.dart';
import '../software_test_helpers.dart';

Widget panel(SoftwareRequirementsCubit cubit) =>
    wrap(SingleChildScrollView(child: SoftwareRequirementsPanel(cubit: cubit)));

void main() {
  testWidgets('shows loading, then every installed tool', (tester) async {
    final service = FakeSoftwareService()
      ..checkCompleter = Completer<CheckSoftwareOutput>();
    final cubit = SoftwareRequirementsCubit(service: service);
    addTearDown(cubit.close);
    await tester.pumpWidget(panel(cubit));
    await tester.pump();
    expect(find.text('Comprobando software…'), findsOneWidget);

    service.checkCompleter!.complete(CheckSoftwareSuccess(reportWith()));
    await tester.pump();
    await tester.pump();
    expect(
      find.text('Todo el software requerido está instalado.'),
      findsOneWidget,
    );
    expect(find.text('Nmap'), findsOneWidget);
    expect(find.text('Nmap version 7.95'), findsOneWidget);
    expect(find.text('Instalar software faltante'), findsNothing);
  });

  testWidgets('shows optional router software with status and hints', (
    tester,
  ) async {
    final report = reportWith().copyWith(
      optionalRouterTools: const [
        RouterOptionalSoftware(tool: RouterAuditTool.nuclei, installed: false),
        RouterOptionalSoftware(
          tool: RouterAuditTool.webdriver,
          installed: true,
        ),
        RouterOptionalSoftware(tool: RouterAuditTool.hydra, installed: true),
      ],
    );
    final service = FakeSoftwareService()
      ..checkOutput = CheckSoftwareSuccess(report);
    final cubit = SoftwareRequirementsCubit(service: service);
    addTearDown(cubit.close);
    await tester.pumpWidget(panel(cubit));
    await tester.pump();

    expect(find.text('Software opcional'), findsOneWidget);
    expect(find.text('Router Audit'), findsOneWidget);
    expect(find.text('Nuclei'), findsOneWidget);
    expect(find.text('(Requiere instalar software)'), findsOneWidget);
    expect(find.textContaining('Descargá nuclei'), findsOneWidget);
    expect(find.text('Instalado · integración pendiente'), findsOneWidget);
  });

  testWidgets('shows audit tools and downloads the missing ones', (
    tester,
  ) async {
    final service = FakeSoftwareService()
      ..checkOutput = CheckSoftwareSuccess(
        reportWith(
          auditTools: auditToolsWith(
            missing: {AuditToolId.nuclei, AuditToolId.searchsploit},
          ),
        ),
      )
      ..auditInstallOutput = InstallAuditToolsSuccess(
        reportWith(auditTools: auditToolsWith()),
      );
    final cubit = SoftwareRequirementsCubit(service: service);
    addTearDown(cubit.close);
    await tester.pumpWidget(panel(cubit));
    await tester.pump();

    expect(find.text('Herramientas de auditoría'), findsOneWidget);
    expect(find.text('Nuclei'), findsOneWidget);
    expect(find.text('SearchSploit'), findsOneWidget);
    expect(find.text('No instalado'), findsNWidgets(2));
    expect(find.byIcon(Icons.download), findsNWidgets(2));

    final nucleiDownload = find.byKey(
      const ValueKey<String>('audit-download-nuclei'),
    );
    await tester.ensureVisible(nucleiDownload);
    await tester.pumpAndSettle();
    await tester.tap(nucleiDownload);
    await tester.pump();

    expect(service.installAuditCalls, 1);
    expect(service.lastInstallAuditInput?.tools, [AuditToolId.nuclei]);
    expect(
      find.textContaining('Nuclei instalada correctamente'),
      findsOneWidget,
    );
  });

  testWidgets('shows missing tools and installs them', (tester) async {
    final service = FakeSoftwareService()
      ..checkOutput = CheckSoftwareSuccess(
        reportWith(missing: {SoftwareToolId.nmap, SoftwareToolId.hashcat}),
      );
    final cubit = SoftwareRequirementsCubit(service: service);
    addTearDown(cubit.close);
    await tester.pumpWidget(panel(cubit));
    await tester.pump();
    expect(find.text('Faltan 2 herramientas requeridas.'), findsOneWidget);
    expect(find.text('Paquetes: hashcat, nmap'), findsOneWidget);
    await tester.ensureVisible(find.text('Instalar software faltante'));
    await tester.tap(find.text('Instalar software faltante'));
    await tester.pump();
    expect(service.installCalls, 1);
    expect(service.lastInstallInput?.packages, ['hashcat', 'nmap']);
    expect(find.text('Software instalado correctamente.'), findsOneWidget);
  });

  testWidgets('shows install progress, errors and version mismatch', (
    tester,
  ) async {
    final service = FakeSoftwareService()
      ..checkOutput = CheckSoftwareSuccess(
        reportWith(
          missing: {SoftwareToolId.nmap},
          dumpVersion: 'hcxdumptool 7.1.2',
          convertVersion: 'hcxpcapngtool 6.3.5',
        ),
      )
      ..installCompleter = Completer<InstallSoftwareOutput>();
    final cubit = SoftwareRequirementsCubit(service: service);
    addTearDown(cubit.close);
    await tester.pumpWidget(panel(cubit));
    await tester.pump();
    expect(find.textContaining('versiones distintas'), findsOneWidget);

    await tester.ensureVisible(find.text('Instalar software faltante'));
    await tester.tap(find.text('Instalar software faltante'));
    await tester.pump();
    expect(find.text('Instalando…'), findsOneWidget);
    expect(find.textContaining('Puede tardar'), findsOneWidget);

    service.installCompleter!.complete(
      const InstallSoftwareFailed(GenericError()),
    );
    await tester.pump();
    expect(find.textContaining('No se pudo instalar'), findsOneWidget);
    expect((cubit.state as SoftwareRequirementsLoaded).installError, isNotNull);
  });

  testWidgets('shows check failures with retry', (tester) async {
    final service = FakeSoftwareService()
      ..checkOutput = const CheckSoftwareFailed(
        CouldNotExecute('software_check_failed'),
      );
    final cubit = SoftwareRequirementsCubit(service: service);
    addTearDown(cubit.close);
    await tester.pumpWidget(panel(cubit));
    await tester.pump();
    expect(find.textContaining('No se pudo comprobar'), findsOneWidget);
    expect(find.text('Reintentar'), findsOneWidget);
    await tester.tap(find.text('Reintentar'));
    await tester.pump();
    expect(service.checkCalls, 2);
  });
}
