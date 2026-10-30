import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/application/theme/app_theme.dart';
import 'package:dry_devil/infrastructure/ioc_manager.dart';
import 'package:dry_devil/integrations/injector/injector.dart';
import 'package:dry_devil/modules/handshake/components/handshake_panel/cubit/handshake_cubit.dart';
import 'package:dry_devil/modules/handshake/components/handshake_panel/cubit/handshake_state.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_session.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_step.dart';
import 'package:dry_devil/modules/handshake/entities/wireless_interface.dart';
import 'package:dry_devil/modules/handshake/services/handshake/input_output/finish_capture/finish_capture_output.dart';
import 'package:dry_devil/modules/handshake/services/handshake/input_output/start_capture/start_capture_output.dart';
import 'package:dry_devil/modules/handshake/services/parser/handshake_parser.dart';
import 'package:dry_devil/modules/hashcat/components/hashcat_panel/cubit/hashcat_cubit.dart';
import 'package:dry_devil/modules/hashcat/components/hashcat_panel/hashcat_panel.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_launch_data.dart';
import 'package:dry_devil/modules/shell/components/app_shell/app_shell.dart';
import 'package:dry_devil/modules/shell/components/app_shell/cubit/app_shell_cubit.dart';
import 'package:dry_devil/modules/shell/components/coming_soon/coming_soon.dart';
import 'package:dry_devil/modules/shell/entities/feature_option.dart';

import '../../test_helpers.dart';
import '../handshake/handshake_test_helpers.dart'
    show
        FakeHandshakeHistoryService,
        FakeHandshakeService,
        FakeProcessHandle,
        captureSessionFrom,
        targetAccessPoint;
import '../hashcat/hashcat_test_helpers.dart' show buildHashcatCubit;

const _conversion = FinishHandshakeCaptureSuccess(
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

/// Cuenta instancias y `close()` del cubit real creado por el shell.
final class TrackingHashcatCubitFactory {
  final List<HashcatLaunchData?> seeds = [];
  final List<HashcatCubit> cubits = [];

  int get calls => cubits.length;

  int get closedCalls => cubits.where((cubit) => cubit.isClosed).length;

  HashcatCubit call(HashcatLaunchData? seed) {
    final cubit = buildHashcatCubit(seed: seed);
    seeds.add(seed);
    cubits.add(cubit);
    return cubit;
  }
}

TrackingHashcatCubitFactory makeFactory() {
  final factory = TrackingHashcatCubitFactory();
  addTearDown(() async {
    for (final cubit in factory.cubits) {
      if (!cubit.isClosed) await cubit.close();
    }
  });
  return factory;
}

void registerIoc({
  required TrackingHashcatCubitFactory factory,
  HandshakeCubit? handshakeCubit,
}) {
  final injector = Injector();
  IoCManager.registerDependencies(injector: injector);
  injector.registerFactory<HashcatCubitFactory>(() => factory.call);
  if (handshakeCubit != null) {
    injector.registerFactory<HandshakeCubit>(() => handshakeCubit);
  }
}

HandshakeCubit makeHandshakeCubit(FakeHandshakeService service) {
  return HandshakeCubit(
    service: service,
    historyService: FakeHandshakeHistoryService(),
    parser: const HandshakeParser(),
  );
}

Future<HandshakeCubit> startCapture(FakeHandshakeService service) async {
  final cubit = makeHandshakeCubit(service);
  await cubit.initialize();
  cubit.selectAccessPoint(targetAccessPoint);
  cubit.setStopAfterFirstHandshake(false);
  cubit.goToStep(HandshakeStep.confirm);
  return cubit;
}

Widget shell(AppShellCubit cubit) => MaterialApp(
  theme: AppTheme.dark(),
  home: AppShell(cubit: cubit),
);

void main() {
  tearDown(IoCManager.reset);

  testWidgets('enters Hashcat from a capture and delegates the reconnect', (
    tester,
  ) async {
    setViewport(tester, const Size(1024, 768));
    final handle = FakeProcessHandle();
    final service = FakeHandshakeService()
      ..captureOutput = StartHandshakeCaptureSuccess(captureSessionFrom(handle))
      ..finishOutput = _conversion;
    final handshakeCubit = await startCapture(service);
    await handshakeCubit.start();
    final factory = makeFactory();
    registerIoc(factory: factory, handshakeCubit: handshakeCubit);
    final shellCubit = AppShellCubit(appLifecycle: FakeAppLifecycle())
      ..select(FeatureOption.handshakeCapture)
      ..togglePanel();
    await tester.pumpWidget(shell(shellCubit));
    await tester.pumpAndSettle();

    await handle.finish(0);
    await tester.pumpAndSettle();

    expect(shellCubit.state.selected, FeatureOption.hashcat);
    expect(factory.calls, 1);
    final seed = factory.seeds.single;
    expect(seed, isNotNull);
    expect(seed!.targetLabel, 'MiRed');
    expect(seed.hashPath, '/tmp/capture.hc22000');
    expect(seed.hashCount, 2);
    expect(seed.networks.single.ssid, 'MiRed');
    expect(seed.captureAt, handshakeCubit.state.finishedAt);
    expect(seed.captureAt, isNotNull);
    expect(find.byType(HashcatPanel), findsOneWidget);
    expect(find.text('Objetivo: MiRed'), findsOneWidget);
    expect(find.text('2 hashes · 1 red'), findsOneWidget);
    expect(find.text('/tmp/capture.hc22000'), findsOneWidget);
    expect(find.text('MiRed'), findsWidgets);
    final panel = tester.widget<HashcatPanel>(find.byType(HashcatPanel));
    expect(
      panel.monitorMode,
      handshakeCubit.state.interfaceMode == WirelessInterfaceMode.monitor,
    );
    expect(panel.onReconnect, isNotNull);
    expect(find.text('Reconectar WiFi'), findsOneWidget);

    await tester.tap(find.text('Reconectar WiFi'));
    await tester.pumpAndSettle();

    expect(service.restoreCalls, 1);
    expect(
      find.text('Adaptador restaurado a modo gestionado.'),
      findsOneWidget,
    );
    final restored = tester.widget<HashcatPanel>(find.byType(HashcatPanel));
    expect(restored.message, handshakeCubit.state.managementMessage);
    expect(find.text('Reconectar WiFi'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('seeds captureAt from startedAt when finishedAt is missing', (
    tester,
  ) async {
    setViewport(tester, const Size(1024, 768));
    final handshakeCubit = makeHandshakeCubit(FakeHandshakeService());
    await handshakeCubit.initialize();
    final startedAt = DateTime.utc(2026, 1, 2, 3, 4, 5);
    final factory = makeFactory();
    registerIoc(factory: factory, handshakeCubit: handshakeCubit);
    final shellCubit = AppShellCubit(appLifecycle: FakeAppLifecycle())
      ..select(FeatureOption.handshakeCapture);

    await tester.pumpWidget(shell(shellCubit));
    await tester.pumpAndSettle();

    // ignore: invalid_use_of_protected_member
    handshakeCubit.emit(
      handshakeCubit.state.copyWith(
        phase: HandshakePhase.finished,
        startedAt: startedAt,
        finishedAt: null,
        conversion: _conversion.conversion,
        hashPath: '/tmp/capture.hc22000',
      ),
    );
    await tester.pumpAndSettle();

    expect(shellCubit.state.selected, FeatureOption.hashcat);
    final seed = factory.seeds.single;
    expect(seed, isNotNull);
    expect(seed!.captureAt, startedAt);
    expect(tester.takeException(), isNull);
  });

  testWidgets('seeds a null captureAt when the capture has no dates', (
    tester,
  ) async {
    setViewport(tester, const Size(1024, 768));
    final handshakeCubit = makeHandshakeCubit(FakeHandshakeService());
    await handshakeCubit.initialize();
    final factory = makeFactory();
    registerIoc(factory: factory, handshakeCubit: handshakeCubit);
    final shellCubit = AppShellCubit(appLifecycle: FakeAppLifecycle())
      ..select(FeatureOption.handshakeCapture);

    await tester.pumpWidget(shell(shellCubit));
    await tester.pumpAndSettle();

    // ignore: invalid_use_of_protected_member
    handshakeCubit.emit(
      handshakeCubit.state.copyWith(
        phase: HandshakePhase.finished,
        conversion: _conversion.conversion,
        hashPath: '/tmp/capture.hc22000',
      ),
    );
    await tester.pumpAndSettle();

    expect(shellCubit.state.selected, FeatureOption.hashcat);
    final seed = factory.seeds.single;
    expect(seed, isNotNull);
    expect(seed!.captureAt, isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('opens Hashcat from the menu with an empty wizard', (
    tester,
  ) async {
    setViewport(tester, const Size(1024, 768));
    final factory = makeFactory();
    registerIoc(factory: factory);
    final shellCubit = AppShellCubit(appLifecycle: FakeAppLifecycle())
      ..select(FeatureOption.hashcat)
      ..togglePanel();

    await tester.pumpWidget(shell(shellCubit));
    await tester.pumpAndSettle();

    expect(find.byType(HashcatPanel), findsOneWidget);
    expect(find.text('Origen de hashes'), findsOneWidget);
    expect(find.textContaining('No hay capturas con hashes'), findsOneWidget);
    expect(factory.calls, 1);
    expect(factory.seeds.single, isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('leaving Hashcat closes its cubit', (tester) async {
    setViewport(tester, const Size(1024, 768));
    final factory = makeFactory();
    registerIoc(factory: factory);
    final shellCubit = AppShellCubit(appLifecycle: FakeAppLifecycle())
      ..select(FeatureOption.hashcat)
      ..togglePanel();

    await tester.pumpWidget(shell(shellCubit));
    await tester.pumpAndSettle();

    final cubit = factory.cubits.single;
    expect(cubit.isClosed, isFalse);

    shellCubit.select(FeatureOption.vulnerabilityScan);
    await tester.pumpAndSettle();

    expect(cubit.isClosed, isTrue);
    expect(factory.closedCalls, 1);
    expect(find.byType(ComingSoon), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('re-entering Hashcat recreates it and uses the new capture', (
    tester,
  ) async {
    setViewport(tester, const Size(1024, 768));
    final handle = FakeProcessHandle();
    final service = FakeHandshakeService()
      ..captureOutput = StartHandshakeCaptureSuccess(captureSessionFrom(handle))
      ..finishOutput = _conversion;
    final handshakeCubit = await startCapture(service);
    final factory = makeFactory();
    registerIoc(factory: factory, handshakeCubit: handshakeCubit);
    final shellCubit = AppShellCubit(appLifecycle: FakeAppLifecycle())
      ..select(FeatureOption.hashcat)
      ..togglePanel();

    await tester.pumpWidget(shell(shellCubit));
    await tester.pumpAndSettle();
    expect(factory.calls, 1);
    expect(factory.seeds.single, isNull);

    shellCubit.select(FeatureOption.handshakeCapture);
    await tester.pumpAndSettle();
    expect(factory.cubits.single.isClosed, isTrue);

    await handshakeCubit.start();
    await handle.finish(0);
    await tester.pumpAndSettle();

    expect(shellCubit.state.selected, FeatureOption.hashcat);
    expect(factory.calls, 2);
    final seed = factory.seeds[1];
    expect(seed, isNotNull);
    expect(seed!.targetLabel, 'MiRed');
    expect(seed.hashPath, '/tmp/capture.hc22000');
    expect(factory.cubits[1].isClosed, isFalse);
    expect(find.text('Objetivo: MiRed'), findsOneWidget);

    shellCubit.select(FeatureOption.vulnerabilityScan);
    await tester.pumpAndSettle();
    expect(factory.cubits[1].isClosed, isTrue);

    shellCubit.select(FeatureOption.hashcat);
    await tester.pumpAndSettle();

    expect(factory.calls, 3);
    expect(factory.seeds[2], seed);
    expect(factory.cubits[2].isClosed, isFalse);
    expect(tester.takeException(), isNull);
  });
}
