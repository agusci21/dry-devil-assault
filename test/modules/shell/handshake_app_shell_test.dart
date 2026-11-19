import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/widgets/dd_speed_dial.dart';
import 'package:dry_devil/infrastructure/ioc_manager.dart';
import 'package:dry_devil/integrations/injector/injector.dart';
import 'package:dry_devil/modules/handshake/components/handshake_history_panel/cubit/handshake_history_cubit.dart';
import 'package:dry_devil/modules/handshake/components/handshake_panel/cubit/handshake_cubit.dart';
import 'package:dry_devil/modules/handshake/components/handshake_panel/cubit/handshake_state.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_session.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_step.dart';
import 'package:dry_devil/modules/handshake/entities/wifi_access_point.dart';
import 'package:dry_devil/modules/handshake/entities/wireless_interface.dart';
import 'package:dry_devil/modules/handshake/services/handshake/input_output/check_environment/check_environment_output.dart';
import 'package:dry_devil/modules/handshake/services/handshake/input_output/finish_capture/finish_capture_output.dart';
import 'package:dry_devil/modules/handshake/services/handshake/input_output/list_interfaces/list_interfaces_output.dart';
import 'package:dry_devil/modules/handshake/services/handshake/input_output/scan_access_points/scan_access_points_output.dart';
import 'package:dry_devil/modules/handshake/services/handshake/input_output/start_capture/start_capture_output.dart';
import 'package:dry_devil/modules/handshake/services/handshake_history/input_output/get_history/get_history_output.dart';
import 'package:dry_devil/modules/handshake/services/parser/handshake_parser.dart';
import 'package:dry_devil/modules/hashcat/components/hashcat_panel/cubit/hashcat_cubit.dart';
import 'package:dry_devil/modules/shell/components/app_shell/app_shell.dart';
import 'package:dry_devil/modules/shell/components/app_shell/cubit/app_shell_cubit.dart';
import 'package:dry_devil/modules/shell/entities/feature_option.dart';

import '../../test_helpers.dart';
import '../handshake/handshake_test_helpers.dart';
import '../hashcat/hashcat_test_helpers.dart' show buildHashcatCubit;

const target = WifiAccessPoint(
  bssid: 'aa:bb:cc:dd:ee:ff',
  ssid: 'MiRed',
  channel: 6,
  frequencyMhz: 2437,
  signalDbm: -45,
  security: 'WPA/WPA2',
);

void registerIoc(HandshakeCubit cubit) {
  final injector = Injector();
  IoCManager.registerDependencies(injector: injector);
  injector.registerFactory<HandshakeCubit>(() => cubit);
  injector.registerFactory<HandshakeHistoryCubit>(
    () => HandshakeHistoryCubit(
      service: FakeHandshakeHistoryService()
        ..loadOutput = const GetHandshakeHistorySuccess([]),
    ),
  );
  injector.registerFactory<HashcatCubitFactory>(
    () =>
        (seed) => buildHashcatCubit(seed: seed),
  );
}

void registerHashcatIoc() {
  final injector = Injector();
  IoCManager.registerDependencies(injector: injector);
  injector.registerFactory<HashcatCubitFactory>(
    () =>
        (seed) => buildHashcatCubit(seed: seed),
  );
}

HandshakeCubit makeCubit(FakeHandshakeService service) {
  return HandshakeCubit(
    service: service,
    historyService: FakeHandshakeHistoryService(),
    parser: const HandshakeParser(),
    networkActivityUseCase: FakeLoadNetworkActivityUseCase(),
  );
}

Widget shell(AppShellCubit cubit) => MaterialApp(
  theme: AppTheme.dark(),
  home: AppShell(cubit: cubit),
);

Future<void> selectHandshake(WidgetTester tester, AppShellCubit cubit) async {
  cubit.select(FeatureOption.handshakeCapture);
  if (cubit.state.panelExpanded) cubit.togglePanel();
  await tester.pumpWidget(shell(cubit));
  await tester.pump();
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
}

void main() {
  tearDown(IoCManager.reset);

  testWidgets('configuring header navigates the handshake wizard', (
    tester,
  ) async {
    setViewport(tester, const Size(1024, 768));
    final service = FakeHandshakeService()
      ..scanOutput = const ScanAccessPointsFailed(
        CouldNotExecute('hcx_scan_start_failed'),
      );
    final cubit = makeCubit(service);
    await cubit.initialize();
    registerIoc(cubit);
    final shellCubit = AppShellCubit(appLifecycle: FakeAppLifecycle());

    await selectHandshake(tester, shellCubit);
    expect(find.text('Captura de handshakes'), findsOneWidget);
    expect(find.text('Paso 1/4 · Adaptador'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.wifi).first);
    await tester.pumpAndSettle();
    expect(find.text('WiFi gestionado · reconectar'), findsOneWidget);
    await tester.tap(find.text('WiFi gestionado · reconectar'));
    await tester.pumpAndSettle();
    expect(service.restoreCalls, 1);

    await tester.tap(find.byIcon(Icons.chevron_right));
    await tester.pump();
    await tester.pump();
    expect(find.text('Paso 2/4 · Red objetivo'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.chevron_left));
    await tester.pump();
    expect(find.text('Paso 1/4 · Adaptador'), findsOneWidget);
  });

  testWidgets('confirm header starts the capture from the app bar', (
    tester,
  ) async {
    setViewport(tester, const Size(1024, 768));
    final handle = FakeProcessHandle();
    final service = FakeHandshakeService()
      ..captureOutput = StartHandshakeCaptureSuccess(
        captureSessionFrom(handle),
      );
    final cubit = makeCubit(service);
    await cubit.initialize();
    cubit.selectAccessPoint(target);
    cubit.goToStep(HandshakeStep.confirm);
    registerIoc(cubit);
    final shellCubit = AppShellCubit(appLifecycle: FakeAppLifecycle());

    await selectHandshake(tester, shellCubit);
    final start = find.byKey(const ValueKey<String>('handshake-start'));
    expect(start, findsOneWidget);
    await tester.tap(start);
    await tester.pump();
    expect(service.startCalls, 1);
    await handle.finish(0);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
  });

  testWidgets('capturing header shows the live target and stop control', (
    tester,
  ) async {
    setViewport(tester, const Size(1024, 768));
    final handle = FakeProcessHandle();
    final service = FakeHandshakeService()
      ..captureOutput = StartHandshakeCaptureSuccess(
        captureSessionFrom(handle),
      );
    final cubit = makeCubit(service);
    await cubit.initialize();
    cubit.selectAccessPoint(target);
    cubit.goToStep(HandshakeStep.confirm);
    await cubit.start();
    registerIoc(cubit);
    final shellCubit = AppShellCubit(appLifecycle: FakeAppLifecycle());

    await selectHandshake(tester, shellCubit);
    expect(find.textContaining('Capturando · 0s · MiRed'), findsOneWidget);
    await tester.tap(
      find.byKey(const ValueKey<String>('handshake-appbar-stop')),
    );
    await tester.pumpAndSettle();
    expect(handle.killCalls, 1);
    await handle.finish(0);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
  });

  testWidgets('capturing header opens the live capture stats from the dial', (
    tester,
  ) async {
    setViewport(tester, const Size(1024, 768));
    final handle = FakeProcessHandle();
    final service = FakeHandshakeService()
      ..captureOutput = StartHandshakeCaptureSuccess(
        captureSessionFrom(handle),
      );
    final cubit = makeCubit(service);
    await cubit.initialize();
    cubit.selectAccessPoint(target);
    cubit.goToStep(HandshakeStep.confirm);
    await cubit.start();
    registerIoc(cubit);
    final shellCubit = AppShellCubit(appLifecycle: FakeAppLifecycle());

    await selectHandshake(tester, shellCubit);
    await tester.tap(find.byIcon(Icons.portable_wifi_off));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.bar_chart));
    await tester.pumpAndSettle();

    final dialog = find.byType(Dialog);
    expect(dialog, findsOneWidget);
    expect(
      find.descendant(
        of: dialog,
        matching: find.text('Estadísticas de captura'),
      ),
      findsOneWidget,
    );
    for (final label in const ['APs', 'Clientes', 'EAPOL', 'PMKID']) {
      expect(
        find.descendant(of: dialog, matching: find.text(label)),
        findsOneWidget,
      );
    }
    expect(
      find.descendant(of: dialog, matching: find.text('Red')),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: dialog,
        matching: find.text('MiRed (aa:bb:cc:dd:ee:ff)'),
      ),
      findsOneWidget,
    );
    await tester.tap(find.text('Cerrar'));
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsNothing);

    await handle.finish(0);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
  });

  testWidgets('capturing header fits the 480x320 LCD', (tester) async {
    setViewport(tester, const Size(480, 320));
    final handle = FakeProcessHandle();
    final service = FakeHandshakeService()
      ..captureOutput = StartHandshakeCaptureSuccess(
        captureSessionFrom(handle),
      );
    final cubit = makeCubit(service);
    await cubit.initialize();
    cubit.selectAccessPoint(target);
    cubit.goToStep(HandshakeStep.confirm);
    await cubit.start();
    registerIoc(cubit);
    final shellCubit = AppShellCubit(appLifecycle: FakeAppLifecycle());

    await selectHandshake(tester, shellCubit);
    expect(
      find.byKey(const ValueKey<String>('handshake-appbar-stop')),
      findsOneWidget,
    );
    expect(find.byIcon(Icons.portable_wifi_off), findsOneWidget);
    expect(tester.takeException(), isNull);
    await handle.finish(0);
    await tester.pump();
  });

  testWidgets('capturing header summarizes multiple targets', (tester) async {
    setViewport(tester, const Size(1024, 768));
    final handle = FakeProcessHandle();
    final service = FakeHandshakeService()
      ..captureOutput = StartHandshakeCaptureSuccess(
        captureSessionFrom(handle),
      );
    final cubit = makeCubit(service);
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
    registerIoc(cubit);
    final shellCubit = AppShellCubit(appLifecycle: FakeAppLifecycle());

    await selectHandshake(tester, shellCubit);
    expect(find.textContaining('Capturando · 0s · 2 redes'), findsOneWidget);
    await handle.finish(0);
    await tester.pump();
  });

  testWidgets('finished header opens history for handshakes', (tester) async {
    setViewport(tester, const Size(1024, 768));
    final handle = FakeProcessHandle();
    final service = FakeHandshakeService()
      ..captureOutput = StartHandshakeCaptureSuccess(
        captureSessionFrom(handle),
      );
    final cubit = makeCubit(service);
    await cubit.initialize();
    cubit.selectAccessPoint(target);
    cubit.setStopAfterFirstHandshake(false);
    cubit.goToStep(HandshakeStep.confirm);
    await cubit.start();
    await handle.finish(0);
    await Future<void>.value();
    await Future<void>.value();
    registerIoc(cubit);
    final shellCubit = AppShellCubit(appLifecycle: FakeAppLifecycle());

    await selectHandshake(tester, shellCubit);
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.textContaining('Completada'), findsWidgets);
    await tester.tap(find.byIcon(Icons.wifi));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Ver eventos'), findsOneWidget);
    expect(find.text('Historial de handshakes'), findsOneWidget);
    expect(find.text('Apagar'), findsOneWidget);

    await tester.tap(find.text('Ver eventos'));
    await tester.pumpAndSettle();
    expect(cubit.state.view, HandshakeResultView.events);
    await tester.tap(find.byIcon(Icons.wifi));
    await tester.pumpAndSettle();
    expect(find.text('Ver resumen'), findsOneWidget);

    await tester.tap(find.text('Historial de handshakes'));
    await tester.pumpAndSettle();
    expect(find.text('Handshakes'), findsOneWidget);
    expect(find.text('Escaneos'), findsOneWidget);
  });

  testWidgets('a successful capture navigates to the Hashcat screen', (
    tester,
  ) async {
    setViewport(tester, const Size(1024, 768));
    final handle = FakeProcessHandle();
    final service = FakeHandshakeService()
      ..captureOutput = StartHandshakeCaptureSuccess(captureSessionFrom(handle))
      ..finishOutput = const FinishHandshakeCaptureSuccess(
        HandshakeConversion(
          hashCount: 2,
          eapolCount: 1,
          pmkidCount: 1,
          essidCount: 1,
          networks: [
            HandshakeNetwork(
              bssid: 'aa:bb:cc:dd:ee:ff',
              ssid: 'MiRed',
              eapolCount: 1,
              pmkidCount: 1,
            ),
          ],
        ),
      );
    final cubit = makeCubit(service);
    await cubit.initialize();
    cubit.selectAccessPoint(target);
    cubit.setStopAfterFirstHandshake(false);
    cubit.goToStep(HandshakeStep.confirm);
    await cubit.start();
    registerIoc(cubit);
    final shellCubit = AppShellCubit(appLifecycle: FakeAppLifecycle());

    await selectHandshake(tester, shellCubit);
    expect(find.textContaining('Capturando · 0s · MiRed'), findsOneWidget);
    await handle.finish(0);
    await tester.pumpAndSettle();
    expect(shellCubit.state.selected, FeatureOption.hashcat);
    expect(find.text('MiRed'), findsWidgets);
    expect(find.text('Paso 1/7 · Hash · 2 hashes'), findsOneWidget);
    expect(
      find.textContaining('BSSID: aa:bb:cc:dd:ee:ff · 2 hashes'),
      findsOneWidget,
    );
    expect(cubit.state.interfaceMode, WirelessInterfaceMode.managed);
    await tester.tap(find.byIcon(Icons.apps));
    await tester.pumpAndSettle();
    expect(find.text('Reconectar WiFi'), findsOneWidget);
    await tester.tap(find.text('Reconectar WiFi'));
    await tester.pumpAndSettle();
    expect(service.restoreCalls, 1);
    expect(
      find.text('Adaptador restaurado a modo gestionado.'),
      findsOneWidget,
    );
    await tester.tap(find.byIcon(Icons.apps));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.wifi), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the dial can stop an active discovery', (tester) async {
    setViewport(tester, const Size(1024, 768));
    final handle = FakeProcessHandle();
    final service = FakeHandshakeService()
      ..scanOutput = ScanAccessPointsSuccess(scanSessionFrom(handle));
    final cubit = makeCubit(service);
    await cubit.initialize();
    registerIoc(cubit);
    final shellCubit = AppShellCubit(appLifecycle: FakeAppLifecycle());

    await selectHandshake(tester, shellCubit);
    await tester.tap(find.byIcon(Icons.chevron_right));
    await tester.pump();
    await tester.pump();
    expect(cubit.state.scanning, isTrue);
    await tester.tap(find.byIcon(Icons.portable_wifi_off));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Detener búsqueda'), findsNWidgets(2));
    await tester.tap(find.text('Detener búsqueda').last);
    await tester.pump();
    expect(handle.killCalls, 1);
    await handle.finish(0);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
  });

  testWidgets('shows the unknown-mode icon when the environment fails', (
    tester,
  ) async {
    setViewport(tester, const Size(1024, 768));
    final service = FakeHandshakeService()
      ..environmentOutput = const CheckHandshakeEnvironmentFailed(
        CouldNotExecute('hcxdumptool_not_found'),
      )
      ..interfacesOutput = const ListWirelessInterfacesSuccess([]);
    final cubit = makeCubit(service);
    await cubit.initialize();
    registerIoc(cubit);
    final shellCubit = AppShellCubit(appLifecycle: FakeAppLifecycle());

    await selectHandshake(tester, shellCubit);
    expect(cubit.state.interfaceMode, WirelessInterfaceMode.unknown);
    expect(
      find.descendant(
        of: find.byType(DdSpeedDial),
        matching: find.byIcon(Icons.wifi_find),
      ),
      findsOneWidget,
    );
  });

  testWidgets('opens Hashcat from the menu without a previous capture', (
    tester,
  ) async {
    setViewport(tester, const Size(1024, 768));
    registerHashcatIoc();
    final shellCubit = AppShellCubit(appLifecycle: FakeAppLifecycle())
      ..select(FeatureOption.hashcat)
      ..togglePanel();
    await tester.pumpWidget(shell(shellCubit));
    await tester.pumpAndSettle();
    expect(find.text('Hashcat'), findsWidgets);
    expect(find.text('Origen de hashes'), findsOneWidget);
    expect(find.textContaining('No hay capturas con hashes'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
