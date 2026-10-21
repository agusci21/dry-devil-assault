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
    expect(find.text('Detener'), findsOneWidget);
    expect(find.text('Editar'), findsNothing);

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
    expect(find.text('Editar'), findsOneWidget);
    expect(find.text('Nuevo'), findsOneWidget);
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

    await tester.tap(find.text('Detener'));
    await tester.pumpAndSettle();

    expect(find.text('Detenido'), findsOneWidget);
    expect(handle.killCalls, 1);
    expect(find.text('Editar'), findsOneWidget);
    await handle.finish(0);
    await tester.pump();
  });

  testWidgets('edit and new scan buttons drive the cubit', (tester) async {
    setViewport(tester, const Size(480, 320));
    final (cubit, handle) = await _running();
    addTearDown(cubit.close);
    await tester.pumpWidget(_wrap(cubit));
    await tester.pumpAndSettle();
    await handle.finish(0);
    await tester.pump();
    await tester.pumpAndSettle();

    await tester.tap(find.text('Editar'));
    await tester.pumpAndSettle();
    expect(cubit.state.phase, NmapPhase.configuring);
    expect(cubit.state.step, NmapStep.confirm);
    expect(find.text('Sin estado'), findsOneWidget);

    await tester.tap(find.text('Nuevo'));
    await tester.pumpAndSettle();
    expect(cubit.state.step, NmapStep.target);
    expect(cubit.state.config.targets, '192.168.54.123');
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
}
