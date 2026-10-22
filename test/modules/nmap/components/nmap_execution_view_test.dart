import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/nmap/components/nmap_panel/cubit/nmap_cubit.dart';
import 'package:dry_devil/modules/nmap/components/nmap_panel/cubit/nmap_state.dart';
import 'package:dry_devil/modules/nmap/components/nmap_panel/widgets/nmap_execution_view.dart';
import 'package:dry_devil/modules/nmap/entities/nmap_scan_config.dart';
import 'package:dry_devil/modules/nmap/entities/nmap_session.dart';
import 'package:dry_devil/modules/nmap/services/command_builder/nmap_command_builder.dart';
import 'package:dry_devil/modules/nmap/services/nmap/input_output/start_nmap_scan/start_nmap_scan_output.dart';
import 'package:dry_devil/modules/nmap/services/report_parser/nmap_report_parser.dart';

import '../../../test_helpers.dart';
import '../nmap_test_helpers.dart';

Widget _wrap(NmapCubit cubit) {
  return MaterialApp(
    theme: AppTheme.dark(),
    home: Scaffold(
      body: Padding(
        padding: const EdgeInsets.all(DdSpacing.sm),
        child: NmapExecutionView(cubit: cubit),
      ),
    ),
  );
}

Future<NmapCubit> _cubit({FakeNmapService? service}) async {
  final cubit = NmapCubit(
    service: service ?? FakeNmapService(),
    builder: const NmapCommandBuilder(),
    reportParser: const NmapReportParser(),
    historyService: FakeNmapHistoryService(),
  );
  await cubit.initialize();
  cubit.updateConfig(const NmapScanConfig(targets: '127.0.0.1'));
  cubit.goToStep(NmapStep.confirm);
  return cubit;
}

Future<(NmapCubit, FakeProcessHandle)> _running({
  FakeNmapService? service,
}) async {
  final handle = FakeProcessHandle();
  final fake = service ?? FakeNmapService();
  fake.startOutput = StartNmapScanSuccess(fakeSession(handle));
  final cubit = await _cubit(service: fake);
  await cubit.start();
  return (cubit, handle);
}

void main() {
  testWidgets('shows the running state with an empty console', (tester) async {
    setViewport(tester, const Size(480, 320));
    final (cubit, handle) = await _running();
    addTearDown(cubit.close);

    await tester.pumpWidget(_wrap(cubit));
    await tester.pumpAndSettle();

    expect(find.text('Ejecutando…'), findsOneWidget);
    expect(find.text('Esperando salida de nmap…'), findsOneWidget);
    expect(find.byIcon(Icons.stop), findsOneWidget);
    expect(find.text('Detener'), findsNothing);
    expect(find.byIcon(Icons.edit_outlined), findsNothing);

    await handle.finish(0);
    await tester.pump();
  });

  testWidgets('renders output lines and completes', (tester) async {
    setViewport(tester, const Size(480, 320));
    final (cubit, handle) = await _running();
    addTearDown(cubit.close);
    await tester.pumpWidget(_wrap(cubit));
    await tester.pumpAndSettle();

    handle.emitStdout('line one');
    handle.emitStderr('line two');
    await tester.pump();
    await tester.pumpAndSettle();
    expect(find.text('line one'), findsOneWidget);
    expect(find.text('line two'), findsOneWidget);
    expect(find.text('2 líneas'), findsOneWidget);

    await handle.finish(0);
    await tester.pump();
    await tester.pumpAndSettle();

    expect(find.text('Completado'), findsOneWidget);
    expect(find.byIcon(Icons.edit_outlined), findsOneWidget);
    expect(find.byIcon(Icons.add), findsOneWidget);
    expect(find.byIcon(Icons.stop), findsNothing);
  });

  testWidgets('shows a failed exit code', (tester) async {
    setViewport(tester, const Size(480, 320));
    final (cubit, handle) = await _running();
    addTearDown(cubit.close);
    await tester.pumpWidget(_wrap(cubit));
    await tester.pumpAndSettle();

    await handle.finish(2);
    await tester.pump();
    await tester.pumpAndSettle();

    expect(find.text('Falló (código 2)'), findsOneWidget);
  });

  testWidgets('shows a start failure', (tester) async {
    setViewport(tester, const Size(480, 320));
    final service = FakeNmapService()
      ..startOutput = const StartNmapScanFailed(
        CouldNotExecute('start_failed', details: 'no nmap'),
      );
    final cubit = await _cubit(service: service);
    addTearDown(cubit.close);
    await cubit.start();
    await tester.pumpWidget(_wrap(cubit));
    await tester.pumpAndSettle();

    expect(find.text('Falló al iniciar'), findsOneWidget);
    expect(find.text('no nmap'), findsOneWidget);
  });

  testWidgets('stop marks the run as cancelled', (tester) async {
    setViewport(tester, const Size(480, 320));
    final (cubit, handle) = await _running();
    addTearDown(cubit.close);
    await tester.pumpWidget(_wrap(cubit));
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.stop));
    await tester.pumpAndSettle();

    expect(find.text('Detenido'), findsOneWidget);
    expect(handle.killCalls, 1);
    expect(find.byIcon(Icons.edit_outlined), findsOneWidget);
    await handle.finish(0);
    await tester.pump();
  });

  testWidgets('the edit icon drives the cubit', (tester) async {
    setViewport(tester, const Size(480, 320));
    final (cubit, handle) = await _running();
    addTearDown(cubit.close);
    await tester.pumpWidget(_wrap(cubit));
    await tester.pumpAndSettle();
    await handle.finish(0);
    await tester.pump();
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.edit_outlined));
    await tester.pumpAndSettle();
    expect(cubit.state.phase, NmapPhase.configuring);
    expect(cubit.state.step, NmapStep.confirm);
    expect(find.text('Sin estado'), findsOneWidget);
    expect(find.byIcon(Icons.add), findsNothing);
  });

  testWidgets('the new scan icon drives the cubit', (tester) async {
    setViewport(tester, const Size(480, 320));
    final (cubit, handle) = await _running();
    addTearDown(cubit.close);
    await tester.pumpWidget(_wrap(cubit));
    await tester.pumpAndSettle();
    await handle.finish(0);
    await tester.pump();
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.add));
    await tester.pumpAndSettle();
    expect(cubit.state.step, NmapStep.target);
    expect(cubit.state.config.targets, '192.168.54.0/24');
  });

  testWidgets('auto-follow pauses when scrolling up and can resume', (
    tester,
  ) async {
    setViewport(tester, const Size(480, 320));
    final (cubit, handle) = await _running();
    addTearDown(cubit.close);
    await tester.pumpWidget(_wrap(cubit));
    await tester.pumpAndSettle();

    for (var i = 0; i < 40; i++) {
      handle.emitStdout('line $i');
    }
    await tester.pump();
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.vertical_align_bottom), findsOneWidget);

    await tester.tap(find.byIcon(Icons.keyboard_arrow_up));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.pause), findsOneWidget);

    await tester.tap(find.byIcon(Icons.pause));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.vertical_align_bottom), findsOneWidget);

    await handle.finish(0);
    await tester.pump();
  });

  testWidgets('shows the truncation notice', (tester) async {
    setViewport(tester, const Size(480, 320));
    final handle = FakeProcessHandle();
    final session = NmapSession(
      stdoutLines: Stream<String>.fromIterable(
        List<String>.generate(NmapCubit.maxOutputLines + 1, (i) => 'line $i'),
      ),
      stderrLines: const Stream<String>.empty(),
      exitCode: Future.value(0),
      stop: handle.kill,
      reportXml: Future<String?>.value(),
    );
    final service = FakeNmapService()
      ..startOutput = StartNmapScanSuccess(session);
    final cubit = await _cubit(service: service);
    addTearDown(cubit.close);
    await cubit.start();
    await tester.pump();
    await tester.pump();
    await tester.pumpWidget(_wrap(cubit));
    await tester.pumpAndSettle();

    expect(find.text('Salida recortada para ahorrar memoria.'), findsOneWidget);
  });

  testWidgets('shows the dedicated results screen and inspects hosts', (
    tester,
  ) async {
    setViewport(tester, const Size(480, 320));
    final (cubit, handle) = await _finishedWithReport();
    addTearDown(cubit.close);
    await tester.pumpWidget(_wrap(cubit));
    await tester.pumpAndSettle();

    expect(find.text('10.0.0.1'), findsOneWidget);
    expect(find.text('10.0.0.2'), findsOneWidget);
    expect(find.text('router.local'), findsOneWidget);

    await tester.tap(find.text('router.local'));
    await tester.pumpAndSettle();

    expect(find.text('Resumen'), findsOneWidget);
    expect(find.text('Puertos (1)'), findsOneWidget);
    expect(find.textContaining('OpenSSH 9.6'), findsOneWidget);
    expect(find.text('Scripts NSE (1)'), findsOneWidget);
    expect(find.text('Ruta (1 saltos)'), findsOneWidget);
    expect(find.byIcon(Icons.arrow_back), findsNothing);
    expect(find.byIcon(Icons.chevron_left), findsNothing);

    cubit.setHostDetailOpen(false);
    await tester.pumpAndSettle();
    expect(find.text('router.local'), findsOneWidget);

    cubit.showConsole();
    await tester.pumpAndSettle();
    expect(find.text('0 líneas'), findsOneWidget);

    cubit.showResults();
    await tester.pumpAndSettle();
    expect(find.text('router.local'), findsOneWidget);

    await handle.finish(0);
    await tester.pump();
  });

  testWidgets('shows the failed outcome on the results screen', (tester) async {
    setViewport(tester, const Size(480, 320));
    final (cubit, handle) = await _finishedWithReport(exitCode: 1);
    addTearDown(cubit.close);
    await tester.pumpWidget(_wrap(cubit));
    await tester.pumpAndSettle();

    expect(cubit.state.outcome, NmapRunOutcome.failed);
    expect(find.text('router.local'), findsOneWidget);
    await handle.finish(1);
  });

  testWidgets('shows report loading while the XML is read', (tester) async {
    setViewport(tester, const Size(480, 320));
    final completer = Completer<String?>();
    final (cubit, handle) = await _finishedWithReport(
      reportXml: completer.future,
    );
    addTearDown(cubit.close);
    await tester.pumpWidget(_wrap(cubit));
    await tester.pump();

    expect(find.text('Procesando descubrimientos…'), findsOneWidget);
    expect(find.text('router.local'), findsNothing);

    completer.complete(_reportXml);
    await tester.pump();
    await tester.pumpAndSettle();

    expect(find.text('router.local'), findsOneWidget);
    await handle.finish(0);
  });

  testWidgets('shows a report error above the console', (tester) async {
    setViewport(tester, const Size(480, 320));
    final (cubit, handle) = await _finishedWithReport(xml: '<nmaprun><host>');
    addTearDown(cubit.close);
    await tester.pumpWidget(_wrap(cubit));
    await tester.pumpAndSettle();

    expect(find.textContaining('Etiqueta sin cerrar'), findsOneWidget);
    expect(find.text('0 líneas'), findsOneWidget);
    expect(find.textContaining('2 hosts'), findsNothing);
    await handle.finish(0);
  });

  testWidgets('keeps the console when the report has no hosts', (tester) async {
    setViewport(tester, const Size(480, 320));
    final (cubit, handle) = await _finishedWithReport(
      xml: '<nmaprun><runstats><hosts up="0" down="0" total="0"/></runstats></nmaprun>',
    );
    addTearDown(cubit.close);
    await tester.pumpWidget(_wrap(cubit));
    await tester.pumpAndSettle();

    expect(find.text('0 líneas'), findsOneWidget);
    expect(find.text('Sin hosts detectados.'), findsNothing);

    cubit.showResults();
    await tester.pumpAndSettle();
    expect(find.text('Sin hosts detectados.'), findsOneWidget);
    await handle.finish(0);
  });
}

const String _reportXml = '''
<nmaprun>
  <host>
    <status state="up"/>
    <address addr="10.0.0.1" addrtype="ipv4"/>
    <hostnames><hostname name="router.local" type="PTR"/></hostnames>
    <ports>
      <port protocol="tcp" portid="22">
        <state state="open" reason="syn-ack"/>
        <service name="ssh" product="OpenSSH" version="9.6"/>
      </port>
    </ports>
    <os><osmatch name="Linux 5.X" accuracy="98"/></os>
    <hostscript><script id="smb-os-discovery" output="Linux"/></hostscript>
    <trace><hop ttl="1" ipaddr="10.0.0.254" rtt="1.2"/></trace>
  </host>
  <host>
    <status state="up"/>
    <address addr="10.0.0.2" addrtype="ipv4"/>
  </host>
  <runstats>
    <finished elapsed="2" exit="0"/>
    <hosts up="2" down="0" total="2"/>
  </runstats>
</nmaprun>
''';

Future<(NmapCubit, FakeProcessHandle)> _finishedWithReport({
  String xml = _reportXml,
  Future<String?>? reportXml,
  int exitCode = 0,
}) async {
  final handle = FakeProcessHandle();
  final service = FakeNmapService()
    ..startOutput = StartNmapScanSuccess(
      fakeSession(handle, reportXml: reportXml ?? Future.value(xml)),
    );
  final cubit = await _cubit(service: service);
  await cubit.start();
  await handle.finish(exitCode);
  return (cubit, handle);
}
