import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/handshake/components/handshake_panel/cubit/handshake_cubit.dart';
import 'package:dry_devil/modules/handshake/components/handshake_panel/handshake_panel.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_step.dart';
import 'package:dry_devil/modules/handshake/entities/wifi_access_point.dart';
import 'package:dry_devil/modules/handshake/services/handshake/input_output/check_environment/check_environment_output.dart';
import 'package:dry_devil/modules/handshake/services/handshake/input_output/list_interfaces/list_interfaces_output.dart';
import 'package:dry_devil/modules/handshake/services/handshake/input_output/scan_access_points/scan_access_points_output.dart';
import 'package:dry_devil/modules/handshake/services/parser/handshake_parser.dart';

import '../../../test_helpers.dart';
import '../handshake_test_helpers.dart';

const target = WifiAccessPoint(
  bssid: 'aa:bb:cc:dd:ee:ff',
  ssid: 'MiRed',
  channel: 6,
  frequencyMhz: 2437,
  signalDbm: -45,
  security: 'WPA/WPA2',
);

Widget panel(HandshakeCubit cubit) => wrap(
  SizedBox(height: 600, child: HandshakePanel(cubit: cubit, ownsCubit: false)),
);

HandshakeCubit cubitWith(FakeHandshakeService service) {
  final cubit = HandshakeCubit(
    service: service,
    historyService: FakeHandshakeHistoryService(),
    parser: const HandshakeParser(),
    networkActivityUseCase: FakeLoadNetworkActivityUseCase(),
  );
  addTearDown(cubit.close);
  return cubit;
}

void main() {
  testWidgets('shows tools, adapter and starts discovery', (tester) async {
    final service = FakeHandshakeService()
      ..scanOutput = const ScanAccessPointsFailed(GenericError());
    final cubit = cubitWith(service);
    await cubit.initialize();
    await tester.pumpWidget(panel(cubit));
    await tester.pump();

    expect(find.text('Herramientas'), findsOneWidget);
    expect(find.textContaining('hcxdumptool 7.0.1'), findsWidgets);
    expect(find.text('wlan1'), findsWidgets);
    expect(find.text('Buscar redes'), findsOneWidget);

    await tester.ensureVisible(find.text('Buscar redes'));
    await tester.pump();
    await tester.tap(find.text('Buscar redes'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));
    expect(service.scanCalls, 1);
    expect(cubit.state.step, HandshakeStep.target);
    expect(find.text('Red objetivo'), findsOneWidget);
  });

  testWidgets('lists discovered networks and selects a target', (tester) async {
    final handle = FakeProcessHandle();
    final service = FakeHandshakeService()
      ..scanOutput = ScanAccessPointsSuccess(scanSessionFrom(handle));
    final cubit = cubitWith(service);
    await cubit.initialize();
    cubit.nextStep();
    await tester.pumpWidget(panel(cubit));
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1));
    expect(cubit.state.scanning, isTrue);
    handle.emitStdout(' 6|08:43:02|08:43:02| -45|aabbccddeeff|MiRed');
    handle.emitStdout(' 11|08:43:03|08:43:03| -60|112233445566|Otra');
    await tester.pump();
    await tester.pump();
    expect(cubit.state.accessPoints, hasLength(2));
    expect(cubit.state.step.label, 'Red objetivo');
    cubit.stopScan();
    await handle.finish(0);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));
    expect(find.text('MiRed'), findsWidgets);
    expect(find.text('Otra'), findsWidgets);

    await tester.ensureVisible(find.text('MiRed').first);
    await tester.pump();
    await tester.tap(find.text('MiRed').first);
    await tester.pump();
    expect(cubit.state.config.target, target);
    expect(find.text('MiRed'), findsWidgets);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));
  });

  testWidgets('edits options and previews the command', (tester) async {
    final service = FakeHandshakeService();
    final cubit = cubitWith(service);
    await cubit.initialize();
    cubit.selectAccessPoint(target);
    cubit.goToStep(HandshakeStep.options);
    await tester.pumpWidget(panel(cubit));
    await tester.pump();

    expect(find.text('Modo de captura'), findsOneWidget);
    await tester.ensureVisible(find.text('Modo pasivo'));
    await tester.pump();
    await tester.tap(find.text('Modo pasivo'));
    await tester.pump();
    expect(cubit.state.config.passive, isFalse);
    expect(find.text('Modo activo'), findsWidgets);

    expect(cubit.state.config.stopAfterFirstHandshake, isTrue);
    await tester.ensureVisible(find.text('Detener al primer handshake'));
    await tester.pump();
    await tester.tap(find.text('Detener al primer handshake'));
    await tester.pump();
    expect(cubit.state.config.stopAfterFirstHandshake, isFalse);
    expect(find.text('Seguir capturando'), findsWidgets);
    await tester.tap(find.text('Seguir capturando'));
    await tester.pump();
    expect(cubit.state.config.stopAfterFirstHandshake, isTrue);

    await tester.ensureVisible(
      find.byKey(const ValueKey('handshake-duration-inc')),
    );
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('handshake-duration-inc')));
    await tester.pump();
    expect(cubit.state.config.durationMinutes, 1);
    expect(find.text('1 min'), findsWidgets);

    cubit.goToStep(HandshakeStep.confirm);
    await tester.pump();
    expect(find.text('Comando a ejecutar'), findsOneWidget);
    expect(find.textContaining('hcxdumptool -i wlan1'), findsOneWidget);
    expect(find.text('Iniciar captura'), findsNothing);
    expect(find.textContaining('Detener al primer handshake'), findsOneWidget);
  });

  testWidgets('global capture hides the auto-stop toggle', (tester) async {
    final service = FakeHandshakeService();
    final cubit = cubitWith(service);
    await cubit.initialize();
    cubit.goToStep(HandshakeStep.options);
    await tester.pumpWidget(panel(cubit));
    await tester.pump();

    expect(cubit.state.config.stopAfterFirstHandshake, isFalse);
    expect(find.text('Seguir capturando'), findsNothing);
    expect(find.text('Detener al primer handshake'), findsNothing);
    expect(find.textContaining('no hay auto-stop'), findsOneWidget);
  });

  testWidgets('shows empty and error states', (tester) async {
    final service = FakeHandshakeService()
      ..environmentOutput = const CheckHandshakeEnvironmentFailed(
        CouldNotExecute('hcxdumptool_not_found'),
      )
      ..interfacesOutput = const ListWirelessInterfacesFailed(
        CouldNotExecute('wireless_interfaces_failed'),
      );
    final cubit = cubitWith(service);
    await cubit.initialize();
    await tester.pumpWidget(panel(cubit));
    await tester.pump();
    expect(find.textContaining('Falta hcxdumptool'), findsOneWidget);
    expect(find.textContaining('interfaces WiFi'), findsOneWidget);
    expect(find.text('Reintentar'), findsWidgets);
  });

  testWidgets('shows the managed-mode notice after reconnecting', (
    tester,
  ) async {
    final cubit = cubitWith(FakeHandshakeService());
    await cubit.initialize();
    await cubit.reconnectInterface();
    await tester.pumpWidget(panel(cubit));
    await tester.pump();
    expect(
      find.textContaining('Adaptador restaurado a modo gestionado'),
      findsOneWidget,
    );
  });

  testWidgets('shows global environment and privilege alerts', (tester) async {
    final failing = FakeHandshakeService()
      ..environmentOutput = const CheckHandshakeEnvironmentFailed(
        CouldNotExecute('hcxdumptool_not_found'),
      );
    final cubit = cubitWith(failing);
    await cubit.initialize();
    cubit.goToStep(HandshakeStep.target);
    await tester.pumpWidget(panel(cubit));
    await tester.pump();
    expect(find.textContaining('Falta hcxdumptool'), findsOneWidget);
    expect(find.text('Reintentar'), findsOneWidget);

    final nonRoot = FakeHandshakeService()
      ..environmentOutput = const CheckHandshakeEnvironmentSuccess(
        toolInfo: defaultToolInfo,
        isRoot: false,
      );
    final cubit2 = cubitWith(nonRoot);
    await cubit2.initialize();
    cubit2.goToStep(HandshakeStep.target);
    await tester.pumpWidget(panel(cubit2));
    await tester.pump();
    expect(find.textContaining('necesita root'), findsOneWidget);
  });
}
