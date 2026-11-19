import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/widgets/dd_button.dart';
import 'package:dry_devil/modules/handshake/components/handshake_panel/cubit/handshake_cubit.dart';
import 'package:dry_devil/modules/handshake/components/handshake_panel/cubit/handshake_state.dart';
import 'package:dry_devil/modules/handshake/components/handshake_panel/steps/handshake_adapter_step.dart';
import 'package:dry_devil/modules/handshake/components/handshake_panel/steps/handshake_confirm_step.dart';
import 'package:dry_devil/modules/handshake/components/handshake_panel/steps/handshake_options_step.dart';
import 'package:dry_devil/modules/handshake/components/handshake_panel/steps/handshake_target_step.dart';
import 'package:dry_devil/modules/handshake/components/handshake_panel/widgets/handshake_option_tile.dart';
import 'package:dry_devil/modules/handshake/domain/usecases/network_activity/output/load_network_activity_output.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_backend.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_band.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_config.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_step.dart';
import 'package:dry_devil/modules/handshake/entities/hcx_command.dart';
import 'package:dry_devil/modules/handshake/entities/network_activity.dart';
import 'package:dry_devil/modules/handshake/entities/wifi_access_point.dart';
import 'package:dry_devil/modules/handshake/entities/wireless_interface.dart';
import 'package:dry_devil/modules/handshake/services/parser/handshake_parser.dart';

import '../../../test_helpers.dart';
import '../handshake_test_helpers.dart';

const _target = WifiAccessPoint(
  bssid: 'aa:bb:cc:dd:ee:ff',
  ssid: 'MiRed',
  channel: 6,
  frequencyMhz: 2437,
  signalDbm: -45,
);

const _second = WifiAccessPoint(
  bssid: 'aa:bb:cc:dd:ee:02',
  ssid: 'Otra',
  channel: 36,
  frequencyMhz: 5180,
  signalDbm: -60,
);

Future<HandshakeCubit> _cubit(FakeHandshakeService service) async {
  final cubit = HandshakeCubit(
    service: service,
    historyService: FakeHandshakeHistoryService(),
    parser: const HandshakeParser(),
    networkActivityUseCase: FakeLoadNetworkActivityUseCase(),
  );
  addTearDown(cubit.close);
  await cubit.initialize();
  return cubit;
}

Widget _wrap(Widget child) => wrap(SingleChildScrollView(child: child));

void main() {
  testWidgets('adapter step shows loading, empty and selectable states', (
    tester,
  ) async {
    final service = FakeHandshakeService();
    final cubit = await _cubit(service);

    await tester.pumpWidget(
      _wrap(
        HandshakeAdapterStep(
          state: HandshakeState.initial().copyWith(interfacesLoading: true),
          cubit: cubit,
        ),
      ),
    );
    expect(find.text('Buscando adaptadores…'), findsOneWidget);

    await tester.pumpWidget(
      _wrap(
        HandshakeAdapterStep(
          state: HandshakeState.initial().copyWith(
            environmentKnown: true,
            toolInfo: defaultToolInfo,
            backend: HandshakeBackend.hcx7,
            interfaces: const [],
          ),
          cubit: cubit,
        ),
      ),
    );
    expect(find.textContaining('No se encontraron interfaces'), findsOneWidget);
    await tester.ensureVisible(find.text('Actualizar adaptadores'));
    await tester.tap(find.text('Actualizar adaptadores'));
    await tester.pump();
    expect(service.interfaceCalls, 2);

    await tester.pumpWidget(
      _wrap(
        HandshakeAdapterStep(
          state: HandshakeState.initial().copyWith(
            environmentKnown: true,
            toolInfo: defaultToolInfo,
            interfaces: const [
              WirelessInterface(name: 'wlan0', type: 'managed'),
              defaultInterface,
            ],
            config: const HandshakeConfig(interfaceName: 'wlan1'),
          ),
          cubit: cubit,
        ),
      ),
    );
    await tester.tap(find.text('wlan0'));
    await tester.pump();
    expect(cubit.state.config.interfaceName, 'wlan0');
  });

  testWidgets('adapter selects an installed capture backend', (tester) async {
    final cubit = await _cubit(FakeHandshakeService());
    await tester.pumpWidget(
      _wrap(HandshakeAdapterStep(state: cubit.state, cubit: cubit)),
    );
    final airmonTile = find.widgetWithText(HandshakeOptionTile, 'airmon-ng');
    await tester.ensureVisible(airmonTile);
    await tester.tap(airmonTile);
    await tester.pump();
    expect(cubit.state.backend, HandshakeBackend.airmon);
  });

  testWidgets('target step renders all signal strengths', (tester) async {
    final cubit = await _cubit(FakeHandshakeService());
    final accessPoints = [
      const WifiAccessPoint(
        bssid: 'aa:bb:cc:dd:ee:01',
        ssid: 'Cuatro',
        channel: 1,
        frequencyMhz: 2412,
        signalDbm: -45,
      ),
      const WifiAccessPoint(
        bssid: 'aa:bb:cc:dd:ee:02',
        ssid: 'Tres',
        channel: 6,
        frequencyMhz: 2437,
        signalDbm: -60,
      ),
      const WifiAccessPoint(
        bssid: 'aa:bb:cc:dd:ee:03',
        ssid: 'Dos',
        channel: 11,
        frequencyMhz: 2462,
        signalDbm: -75,
      ),
      const WifiAccessPoint(
        bssid: 'aa:bb:cc:dd:ee:04',
        ssid: 'Una',
        channel: 1,
        frequencyMhz: 2412,
        signalDbm: -90,
      ),
    ];
    await tester.pumpWidget(
      _wrap(
        HandshakeTargetStep(
          state: HandshakeState.initial().copyWith(
            step: HandshakeStep.target,
            config: const HandshakeConfig(interfaceName: 'wlan1'),
            accessPoints: accessPoints,
          ),
          cubit: cubit,
        ),
      ),
    );
    expect(find.byIcon(Icons.signal_wifi_4_bar), findsOneWidget);
    expect(find.byIcon(Icons.network_wifi_3_bar), findsOneWidget);
    expect(find.byIcon(Icons.network_wifi_2_bar), findsOneWidget);
    expect(find.byIcon(Icons.network_wifi_1_bar), findsOneWidget);
  });

  testWidgets('confirm step warns when the app is not root', (tester) async {
    final cubit = await _cubit(FakeHandshakeService());
    await tester.pumpWidget(
      _wrap(
        HandshakeConfirmStep(
          state: HandshakeState.initial().copyWith(
            step: HandshakeStep.confirm,
            environmentKnown: true,
            isRoot: false,
            config: const HandshakeConfig(
              interfaceName: 'wlan1',
              targets: [_target],
            ),
            command: const HcxCommand(
              executable: 'hcxdumptool',
              arguments: [],
              summary: 'resumen',
            ),
          ),
          cubit: cubit,
        ),
      ),
    );
    expect(find.textContaining('necesita root'), findsOneWidget);
    expect(find.text('Iniciar captura'), findsNothing);
    expect(find.text('Detener al primer handshake: no'), findsOneWidget);
  });

  testWidgets('target step shows new networks on wide and compact layouts', (
    tester,
  ) async {
    final cubit = await _cubit(FakeHandshakeService());
    const first = WifiAccessPoint(
      bssid: 'aa:bb:cc:dd:ee:01',
      ssid: 'Nueva',
      channel: 1,
      frequencyMhz: 2412,
      signalDbm: -45,
    );
    const second = WifiAccessPoint(
      bssid: 'aa:bb:cc:dd:ee:02',
      ssid: 'Vieja',
      channel: 6,
      frequencyMhz: 2437,
      signalDbm: -60,
    );
    final state = HandshakeState.initial().copyWith(
      step: HandshakeStep.target,
      config: const HandshakeConfig(interfaceName: 'wlan1'),
      accessPoints: const [first, second],
      newAccessPointBssids: const {'aa:bb:cc:dd:ee:01'},
    );
    setViewport(tester, const Size(800, 600));
    await tester.pumpWidget(
      _wrap(HandshakeTargetStep(state: state, cubit: cubit)),
    );
    expect(find.text('Redes nuevas'), findsNothing);
    expect(find.text('NUEVA'), findsWidgets);

    setViewport(tester, const Size(360, 600));
    await tester.pumpWidget(
      _wrap(HandshakeTargetStep(state: state, cubit: cubit)),
    );
    expect(find.text('Redes nuevas'), findsNothing);
  });

  testWidgets('target step supports multiple selection and global capture', (
    tester,
  ) async {
    final cubit = await _cubit(FakeHandshakeService());
    cubit.selectAccessPoint(_target);
    cubit.selectAccessPoint(_second);
    final state = cubit.state.copyWith(
      step: HandshakeStep.target,
      accessPoints: const [_target, _second],
    );
    await tester.pumpWidget(
      _wrap(HandshakeTargetStep(state: state, cubit: cubit)),
    );
    expect(find.text('2 seleccionadas'), findsOneWidget);
    expect(find.text('MiRed'), findsWidgets);
    expect(find.text('Otra'), findsWidgets);
    await tester.tap(find.text('Todas las redes'));
    await tester.pump();
    expect(cubit.state.config.targets, isEmpty);
  });

  testWidgets('confirm and options render multi-target summaries', (
    tester,
  ) async {
    final cubit = await _cubit(FakeHandshakeService());
    const command = HcxCommand(
      executable: 'airodump-ng',
      arguments: [],
      summary: 'resumen global',
    );
    final state = HandshakeState.initial().copyWith(
      step: HandshakeStep.confirm,
      environmentKnown: true,
      isRoot: true,
      config: const HandshakeConfig(
        interfaceName: 'wlan1',
        targets: [_target, _second],
      ),
      command: command,
    );
    await tester.pumpWidget(
      _wrap(HandshakeConfirmStep(state: state, cubit: cubit)),
    );
    expect(find.text('2 redes'), findsWidgets);
    expect(find.textContaining('MiRed'), findsOneWidget);
    expect(find.textContaining('Otra'), findsOneWidget);

    final options = state.copyWith(step: HandshakeStep.options);
    await tester.pumpWidget(
      _wrap(HandshakeOptionsStep(state: options, cubit: cubit)),
    );
    expect(find.text('Redes seleccionadas'), findsOneWidget);
    expect(find.text('2'), findsOneWidget);
  });

  testWidgets('options render a global capture without target rows', (
    tester,
  ) async {
    final cubit = await _cubit(FakeHandshakeService());
    final state = HandshakeState.initial().copyWith(
      step: HandshakeStep.options,
      config: const HandshakeConfig(interfaceName: 'wlan1'),
    );
    await tester.pumpWidget(
      _wrap(HandshakeOptionsStep(state: state, cubit: cubit)),
    );
    expect(find.text('Todas las redes'), findsOneWidget);
    expect(find.text('BSSID'), findsNothing);
  });

  testWidgets('target step shows discovered networks while scanning', (
    tester,
  ) async {
    final cubit = await _cubit(FakeHandshakeService());
    const discovered = WifiAccessPoint(
      bssid: 'aa:bb:cc:dd:ee:01',
      ssid: 'MiRed',
      channel: 1,
      frequencyMhz: 2412,
      signalDbm: -45,
    );
    final state = HandshakeState.initial().copyWith(
      step: HandshakeStep.target,
      config: const HandshakeConfig(interfaceName: 'wlan1'),
      accessPoints: const [discovered],
      newAccessPointBssids: const {'aa:bb:cc:dd:ee:01'},
      scanning: true,
    );
    await tester.pumpWidget(
      _wrap(HandshakeTargetStep(state: state, cubit: cubit)),
    );
    expect(find.text('Buscando redes cercanas…'), findsOneWidget);
    expect(find.text('MiRed'), findsWidgets);
    expect(find.text('NUEVA'), findsWidgets);

    final empty = state.copyWith(accessPoints: const []);
    await tester.pumpWidget(
      _wrap(HandshakeTargetStep(state: empty, cubit: cubit)),
    );
    expect(find.text('Esperando redes…'), findsOneWidget);
  });

  testWidgets('options step offers the band selector', (tester) async {
    final cubit = await _cubit(FakeHandshakeService());
    final state = HandshakeState.initial().copyWith(
      step: HandshakeStep.options,
      config: const HandshakeConfig(interfaceName: 'wlan1'),
      effectiveBand: HandshakeBand.only24,
    );
    await tester.pumpWidget(
      _wrap(HandshakeOptionsStep(state: state, cubit: cubit)),
    );
    expect(find.widgetWithText(DdButton, 'Auto'), findsOneWidget);
    expect(find.widgetWithText(DdButton, '2,4 GHz'), findsOneWidget);
    expect(find.widgetWithText(DdButton, '5 GHz'), findsOneWidget);
    expect(find.text('Banda efectiva'), findsOneWidget);
    expect(find.text('2,4 GHz'), findsNWidgets(2));
    await tester.tap(find.widgetWithText(DdButton, '2,4 GHz'));
    await tester.pump();
    expect(cubit.state.config.band, HandshakeBand.only24);
  });

  testWidgets('options step disables 5 GHz on a 2.4-only adapter', (
    tester,
  ) async {
    final cubit = await _cubit(FakeHandshakeService());
    final state = HandshakeState.initial().copyWith(
      step: HandshakeStep.options,
      interfaces: const [
        WirelessInterface(name: 'wlan1', bands: {1}),
      ],
      config: const HandshakeConfig(interfaceName: 'wlan1'),
    );
    await tester.pumpWidget(
      _wrap(HandshakeOptionsStep(state: state, cubit: cubit)),
    );
    final button = tester.widget<DdButton>(
      find.widgetWithText(DdButton, '5 GHz'),
    );
    expect(button.onPressed, isNull);
    expect(find.textContaining('no soporta 5 GHz'), findsOneWidget);
  });

  testWidgets(
    'options step warns that active airmon global capture is passive',
    (tester) async {
      final cubit = await _cubit(FakeHandshakeService());
      final state = HandshakeState.initial().copyWith(
        step: HandshakeStep.options,
        backend: HandshakeBackend.airmon,
        config: const HandshakeConfig(interfaceName: 'wlan1', passive: false),
      );
      await tester.pumpWidget(
        _wrap(HandshakeOptionsStep(state: state, cubit: cubit)),
      );
      expect(
        find.textContaining('no se enviarán desautenticaciones'),
        findsOneWidget,
      );

      final targeted = state.copyWith(
        config: const HandshakeConfig(
          interfaceName: 'wlan1',
          passive: false,
          targets: [_target],
        ),
      );
      await tester.pumpWidget(
        _wrap(HandshakeOptionsStep(state: targeted, cubit: cubit)),
      );
      expect(
        find.textContaining('no se enviarán desautenticaciones'),
        findsNothing,
      );
    },
  );

  testWidgets('target step shows compact activity dates for a network', (
    tester,
  ) async {
    final cubit = await _cubit(FakeHandshakeService());
    final state = HandshakeState.initial().copyWith(
      step: HandshakeStep.target,
      config: const HandshakeConfig(interfaceName: 'wlan1'),
      accessPoints: const [_target],
      networkActivity: NetworkActivityIndex(
        byBssid: {
          'aa:bb:cc:dd:ee:ff': NetworkActivity(
            bssid: 'aa:bb:cc:dd:ee:ff',
            ssid: 'MiRed',
            lastCaptureAt: DateTime(2026, 11, 19, 10),
            lastCrackedAt: DateTime(2026, 11, 19, 11, 30),
            lastFailedAt: DateTime(2026, 11, 18, 9, 5),
          ),
        },
      ),
    );
    await tester.pumpWidget(
      _wrap(HandshakeTargetStep(state: state, cubit: cubit)),
    );
    expect(
      find.byKey(
        const ValueKey('handshake-activity-capture-aa:bb:cc:dd:ee:ff'),
      ),
      findsOneWidget,
    );
    expect(
      find.byKey(
        const ValueKey('handshake-activity-cracked-aa:bb:cc:dd:ee:ff'),
      ),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('handshake-activity-failed-aa:bb:cc:dd:ee:ff')),
      findsOneWidget,
    );
    expect(find.text('19/11 10:00'), findsOneWidget);
    expect(find.text('19/11 11:30'), findsOneWidget);
    expect(find.text('18/11 09:05'), findsOneWidget);
  });

  testWidgets('target step omits activity dates that do not exist', (
    tester,
  ) async {
    final cubit = await _cubit(FakeHandshakeService());
    final state = HandshakeState.initial().copyWith(
      step: HandshakeStep.target,
      config: const HandshakeConfig(interfaceName: 'wlan1'),
      accessPoints: const [_target],
      networkActivity: NetworkActivityIndex(
        byBssid: {
          'aa:bb:cc:dd:ee:ff': NetworkActivity(
            bssid: 'aa:bb:cc:dd:ee:ff',
            ssid: 'MiRed',
            lastCaptureAt: DateTime(2026, 11, 19, 10),
          ),
        },
      ),
    );
    await tester.pumpWidget(
      _wrap(HandshakeTargetStep(state: state, cubit: cubit)),
    );
    expect(
      find.byKey(
        const ValueKey('handshake-activity-capture-aa:bb:cc:dd:ee:ff'),
      ),
      findsOneWidget,
    );
    expect(
      find.byKey(
        const ValueKey('handshake-activity-cracked-aa:bb:cc:dd:ee:ff'),
      ),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey('handshake-activity-failed-aa:bb:cc:dd:ee:ff')),
      findsNothing,
    );
    expect(find.text('19/11 10:00'), findsOneWidget);
  });

  testWidgets('confirm step repeats activity dates with a legend', (
    tester,
  ) async {
    final cubit = await _cubit(FakeHandshakeService());
    const command = HcxCommand(
      executable: 'hcxdumptool',
      arguments: [],
      summary: 'resumen',
    );
    final state = HandshakeState.initial().copyWith(
      step: HandshakeStep.confirm,
      environmentKnown: true,
      isRoot: true,
      config: const HandshakeConfig(interfaceName: 'wlan1', targets: [_target]),
      command: command,
      networkActivity: NetworkActivityIndex(
        byBssid: {
          'aa:bb:cc:dd:ee:ff': NetworkActivity(
            bssid: 'aa:bb:cc:dd:ee:ff',
            ssid: 'MiRed',
            lastCaptureAt: DateTime(2026, 11, 19, 10),
            lastCrackedAt: DateTime(2026, 11, 19, 11, 30),
            lastFailedAt: DateTime(2026, 11, 18, 9, 5),
          ),
        },
      ),
    );
    await tester.pumpWidget(
      _wrap(HandshakeConfirmStep(state: state, cubit: cubit)),
    );
    expect(
      find.byKey(const ValueKey('handshake-last-capture-aa:bb:cc:dd:ee:ff')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('handshake-last-cracked-aa:bb:cc:dd:ee:ff')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('handshake-last-failed-aa:bb:cc:dd:ee:ff')),
      findsOneWidget,
    );
    expect(
      find.textContaining('Última captura exitosa: 2026-11-19 10:00:00'),
      findsOneWidget,
    );
    expect(
      find.textContaining('Última captura crackeada: 2026-11-19 11:30:00'),
      findsOneWidget,
    );
    expect(
      find.textContaining('Último escaneo sin éxito: 2026-11-18 09:05:00'),
      findsOneWidget,
    );
  });

  testWidgets('confirm step hides absent activity legends', (tester) async {
    final cubit = await _cubit(FakeHandshakeService());
    const command = HcxCommand(
      executable: 'hcxdumptool',
      arguments: [],
      summary: 'resumen',
    );
    final state = HandshakeState.initial().copyWith(
      step: HandshakeStep.confirm,
      environmentKnown: true,
      isRoot: true,
      config: const HandshakeConfig(interfaceName: 'wlan1', targets: [_target]),
      command: command,
      networkActivity: NetworkActivityIndex(
        byBssid: {
          'aa:bb:cc:dd:ee:ff': NetworkActivity(
            bssid: 'aa:bb:cc:dd:ee:ff',
            ssid: 'MiRed',
            lastCrackedAt: DateTime(2026, 11, 19, 11, 30),
          ),
        },
      ),
    );
    await tester.pumpWidget(
      _wrap(HandshakeConfirmStep(state: state, cubit: cubit)),
    );
    expect(
      find.byKey(const ValueKey('handshake-last-cracked-aa:bb:cc:dd:ee:ff')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('handshake-last-capture-aa:bb:cc:dd:ee:ff')),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey('handshake-last-failed-aa:bb:cc:dd:ee:ff')),
      findsNothing,
    );
    expect(find.textContaining('Última captura exitosa'), findsNothing);
    expect(find.textContaining('Último escaneo sin éxito'), findsNothing);
  });
}
