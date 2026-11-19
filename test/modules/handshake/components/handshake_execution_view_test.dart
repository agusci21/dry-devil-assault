import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/widgets/dd_alert.dart';
import 'package:dry_devil/modules/handshake/components/handshake_panel/cubit/handshake_cubit.dart';
import 'package:dry_devil/modules/handshake/components/handshake_panel/cubit/handshake_state.dart';
import 'package:dry_devil/modules/handshake/components/handshake_panel/widgets/handshake_event_view.dart';
import 'package:dry_devil/modules/handshake/components/handshake_panel/widgets/handshake_execution_view.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_event.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_injection_status.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_injection_status_notifier.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_session.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_step.dart';
import 'package:dry_devil/modules/handshake/entities/wifi_access_point.dart';
import 'package:dry_devil/modules/handshake/services/handshake/input_output/finish_capture/finish_capture_output.dart';
import 'package:dry_devil/modules/handshake/services/handshake/input_output/start_capture/start_capture_output.dart';
import 'package:dry_devil/modules/handshake/services/handshake_history/input_output/save_capture/save_capture_output.dart';
import 'package:dry_devil/modules/handshake/services/parser/handshake_parser.dart';

import '../../../test_helpers.dart';
import '../handshake_test_helpers.dart';

const target = WifiAccessPoint(
  bssid: 'aa:bb:cc:dd:ee:ff',
  ssid: 'MiRed',
  channel: 6,
  frequencyMhz: 2437,
  signalDbm: -45,
);

Future<HandshakeCubit> capturing(
  WidgetTester tester,
  FakeHandshakeService service,
  FakeProcessHandle handle,
) async {
  final cubit = HandshakeCubit(
    service: service,
    historyService: FakeHandshakeHistoryService(),
    parser: const HandshakeParser(),
    networkActivityUseCase: FakeLoadNetworkActivityUseCase(),
  );
  addTearDown(cubit.close);
  await cubit.initialize();
  cubit.setStopAfterFirstHandshake(false);
  cubit.selectAccessPoint(target);
  cubit.goToStep(HandshakeStep.confirm);
  await cubit.start();
  await tester.pumpWidget(
    wrap(SizedBox(height: 600, child: HandshakeExecutionView(cubit: cubit))),
  );
  await tester.pump();
  return cubit;
}

void main() {
  testWidgets('shows live events, stops and renders the result', (
    tester,
  ) async {
    final handle = FakeProcessHandle();
    final service = FakeHandshakeService()
      ..captureOutput = StartHandshakeCaptureSuccess(
        captureSessionFrom(handle),
      );
    final cubit = await capturing(tester, service, handle);

    handle.emitStdout('14:22:01 M12   aabbccddeeff 112233445566 MiRed');
    handle.emitStdout('14:22:02 PMKID aabbccddeeff 112233445566 MiRed');
    await tester.pump();
    expect(find.textContaining('Handshake M1+M2 capturado'), findsOneWidget);
    expect(find.textContaining('PMKID capturado'), findsOneWidget);
    expect(
      find.byKey(const ValueKey<String>('handshake-appbar-stop')),
      findsNothing,
    );

    cubit.stop();
    await tester.pump();
    expect(cubit.state.phase, HandshakePhase.finishing);
    expect(handle.killCalls, 1);

    service.finishOutput = const FinishHandshakeCaptureSuccess(
      HandshakeConversion(
        hashCount: 1,
        eapolCount: 1,
        pmkidCount: 0,
        essidCount: 1,
        networks: [
          HandshakeNetwork(
            bssid: 'aa:bb:cc:dd:ee:ff',
            ssid: 'MiRed',
            eapolCount: 1,
            pmkidCount: 0,
          ),
        ],
      ),
    );
    await handle.finish(0);
    await tester.pumpAndSettle();
    expect(find.text('Redes capturadas'), findsOneWidget);
    expect(find.text('Nueva captura'), findsOneWidget);
    expect(find.text('Editar y repetir'), findsOneWidget);
  });

  testWidgets('shows a multi-target result label', (tester) async {
    final handle = FakeProcessHandle();
    final service = FakeHandshakeService()
      ..captureOutput = StartHandshakeCaptureSuccess(
        captureSessionFrom(handle),
      );
    final cubit = HandshakeCubit(
      service: service,
      historyService: FakeHandshakeHistoryService(),
      parser: const HandshakeParser(),
      networkActivityUseCase: FakeLoadNetworkActivityUseCase(),
    );
    addTearDown(cubit.close);
    await cubit.initialize();
    cubit.selectAccessPoint(target);
    cubit.selectAccessPoint(
      const WifiAccessPoint(
        bssid: 'aa:bb:cc:dd:ee:02',
        ssid: 'Otra',
        channel: 36,
        frequencyMhz: 5180,
        signalDbm: -60,
      ),
    );
    cubit.goToStep(HandshakeStep.confirm);
    await cubit.start();
    await tester.pumpWidget(
      wrap(SizedBox(height: 600, child: HandshakeExecutionView(cubit: cubit))),
    );
    await tester.pump();
    await handle.finish(0);
    await tester.pumpAndSettle();
    expect(find.text('2 redes'), findsOneWidget);
  });

  testWidgets('shows the empty-hash explanation', (tester) async {
    final handle = FakeProcessHandle();
    final service = FakeHandshakeService()
      ..captureOutput = StartHandshakeCaptureSuccess(
        captureSessionFrom(handle),
      );
    await capturing(tester, service, handle);
    await handle.finish(0);
    await tester.pumpAndSettle();
    expect(find.text('Sin hashes capturados'), findsOneWidget);
  });

  testWidgets('shows conversion and history warnings in the event view', (
    tester,
  ) async {
    final handle = FakeProcessHandle();
    final service = FakeHandshakeService()
      ..captureOutput = StartHandshakeCaptureSuccess(captureSessionFrom(handle))
      ..finishOutput = const FinishHandshakeCaptureFailed(
        CouldNotExecute('hcx_conversion_failed'),
      );
    final history = FakeHandshakeHistoryService()
      ..saveOutput = const SaveHandshakeCaptureFailed(
        CouldNotExecute('handshake_history_save_failed'),
      );
    final cubit = HandshakeCubit(
      service: service,
      historyService: history,
      parser: const HandshakeParser(),
      networkActivityUseCase: FakeLoadNetworkActivityUseCase(),
    );
    addTearDown(cubit.close);
    await cubit.initialize();
    cubit.selectAccessPoint(target);
    cubit.goToStep(HandshakeStep.confirm);
    await cubit.start();
    await tester.pumpWidget(
      wrap(SizedBox(height: 600, child: HandshakeExecutionView(cubit: cubit))),
    );
    await handle.finish(0);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));
    cubit.showEvents();
    await tester.pump();
    expect(find.textContaining('convertir'), findsOneWidget);
    expect(find.textContaining('guardar en el historial'), findsOneWidget);
  });

  testWidgets('labels an automatic stop as a detected handshake', (
    tester,
  ) async {
    final handle = FakeProcessHandle();
    final service = FakeHandshakeService()
      ..captureOutput = StartHandshakeCaptureSuccess(
        captureSessionFrom(handle),
      );
    final cubit = HandshakeCubit(
      service: service,
      historyService: FakeHandshakeHistoryService(),
      parser: const HandshakeParser(),
      networkActivityUseCase: FakeLoadNetworkActivityUseCase(),
    );
    addTearDown(cubit.close);
    await cubit.initialize();
    cubit.selectAccessPoint(target);
    cubit.setStopAfterFirstHandshake(true);
    cubit.goToStep(HandshakeStep.confirm);
    await cubit.start();
    await tester.pumpWidget(
      wrap(SizedBox(height: 600, child: HandshakeExecutionView(cubit: cubit))),
    );
    handle.emitStdout('14:22:02 M123  112233445566 aabbccddeeff MiRed');
    await tester.pump();
    await handle.finish(0);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));
    expect(find.textContaining('Handshake detectado'), findsOneWidget);
  });

  testWidgets('shows a start failure with retry actions', (tester) async {
    final service = FakeHandshakeService()
      ..captureOutput = const StartHandshakeCaptureFailed(
        CouldNotExecute('hcx_capture_start_failed'),
      );
    final cubit = HandshakeCubit(
      service: service,
      historyService: FakeHandshakeHistoryService(),
      parser: const HandshakeParser(),
      networkActivityUseCase: FakeLoadNetworkActivityUseCase(),
    );
    addTearDown(cubit.close);
    await cubit.initialize();
    cubit.selectAccessPoint(target);
    cubit.goToStep(HandshakeStep.confirm);
    await cubit.start();
    await tester.pumpWidget(
      wrap(SizedBox(height: 600, child: HandshakeExecutionView(cubit: cubit))),
    );
    await tester.pump();
    expect(
      find.textContaining('No se pudo iniciar la captura'),
      findsOneWidget,
    );
    cubit.edit();
    expect(cubit.state.step, HandshakeStep.confirm);
  });

  testWidgets('event console follows, pauses and shows all event styles', (
    tester,
  ) async {
    final now = DateTime.utc(2026);
    final events = <HandshakeEvent>[
      for (final kind in HandshakeEventKind.values)
        HandshakeEvent(text: 'Evento ${kind.name}', kind: kind, timestamp: now),
      for (var index = 0; index < 30; index++)
        HandshakeEvent(
          text: 'Relleno $index',
          kind: HandshakeEventKind.client,
          timestamp: now,
        ),
    ];
    await tester.pumpWidget(
      wrap(
        SizedBox(
          height: 300,
          child: HandshakeEventView(events: events, truncated: true),
        ),
      ),
    );
    expect(find.text('Evento complete'), findsOneWidget);
    expect(
      find.text('Eventos antiguos recortados para ahorrar memoria.'),
      findsOneWidget,
    );
    expect(find.byIcon(Icons.vertical_align_bottom), findsOneWidget);

    await tester.drag(
      find.byType(SingleChildScrollView),
      const Offset(0, -300),
    );
    await tester.pump();
    expect(find.byIcon(Icons.pause), findsOneWidget);
    await tester.tap(find.byIcon(Icons.pause));
    await tester.pump();
    expect(find.byIcon(Icons.vertical_align_bottom), findsOneWidget);
  });

  testWidgets('event console shows the empty label', (tester) async {
    await tester.pumpWidget(
      wrap(
        const SizedBox(
          height: 300,
          child: HandshakeEventView(
            events: [],
            truncated: false,
            emptyLabel: 'Sin eventos',
          ),
        ),
      ),
    );
    expect(find.text('Sin eventos'), findsOneWidget);
  });

  testWidgets('shows the injection warning only while it is a warning', (
    tester,
  ) async {
    setViewport(tester, const Size(480, 320));
    final handle = FakeProcessHandle();
    final notifier = HandshakeInjectionStatusNotifier(
      const HandshakeInjectionStatus(
        phase: HandshakeInjectionPhase.testing,
        message: 'Probando deauth',
      ),
    );
    addTearDown(notifier.dispose);
    final session = HandshakeSession(
      pcapngPath: '/tmp/capture.pcapng',
      hashPath: '/tmp/capture.hc22000',
      stdoutLines: handle.stdoutLines,
      stderrLines: handle.stderrLines,
      exitCode: handle.exitCode,
      stop: handle.kill,
      injectionStatus: notifier,
    );
    final service = FakeHandshakeService()
      ..captureOutput = StartHandshakeCaptureSuccess(session);
    final cubit = HandshakeCubit(
      service: service,
      historyService: FakeHandshakeHistoryService(),
      parser: const HandshakeParser(),
      networkActivityUseCase: FakeLoadNetworkActivityUseCase(),
    );
    await cubit.initialize();
    cubit.selectAccessPoint(target);
    cubit.goToStep(HandshakeStep.confirm);
    await cubit.start();
    await tester.pumpWidget(wrap(HandshakeExecutionView(cubit: cubit)));
    await tester.pump();
    expect(find.byType(DdAlert), findsNothing);

    notifier.value = const HandshakeInjectionStatus(
      phase: HandshakeInjectionPhase.retrying,
      message: 'Reintentando deauth',
    );
    await tester.pump();
    expect(
      find.descendant(
        of: find.byType(DdAlert),
        matching: find.text('Reintentando deauth'),
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);

    notifier.value = const HandshakeInjectionStatus(
      phase: HandshakeInjectionPhase.active,
      message: 'Deauth activo',
    );
    await tester.pump();
    expect(find.byType(DdAlert), findsNothing);

    notifier.value = const HandshakeInjectionStatus(
      phase: HandshakeInjectionPhase.passive,
      message: 'Sin deauth, captura pasiva',
    );
    await tester.pump();
    expect(
      find.descendant(
        of: find.byType(DdAlert),
        matching: find.text('Sin deauth, captura pasiva'),
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);

    cubit.stop();
    await handle.finish(0);
    await tester.pump();
    await cubit.close();
  });
}
