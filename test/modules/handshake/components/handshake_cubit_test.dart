import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/handshake/components/handshake_panel/cubit/handshake_cubit.dart';
import 'package:dry_devil/modules/handshake/components/handshake_panel/cubit/handshake_state.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_backend.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_event.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_band.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_injection_status.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_injection_status_notifier.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_record.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_session.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_step.dart';
import 'package:dry_devil/modules/handshake/entities/hcx_version.dart';
import 'package:dry_devil/modules/handshake/entities/wifi_access_point.dart';
import 'package:dry_devil/modules/handshake/entities/wireless_interface.dart';
import 'package:dry_devil/modules/handshake/services/handshake/input_output/check_environment/check_environment_output.dart';
import 'package:dry_devil/modules/handshake/services/handshake/input_output/finish_capture/finish_capture_output.dart';
import 'package:dry_devil/modules/handshake/services/handshake/input_output/list_interfaces/list_interfaces_output.dart';
import 'package:dry_devil/modules/handshake/services/handshake/input_output/scan_access_points/scan_access_points_output.dart';
import 'package:dry_devil/modules/handshake/services/handshake/input_output/start_capture/start_capture_output.dart';
import 'package:dry_devil/modules/handshake/services/handshake/input_output/restore_interface/restore_interface_output.dart';
import 'package:dry_devil/modules/handshake/services/handshake_history/input_output/save_capture/save_capture_output.dart';
import 'package:dry_devil/modules/handshake/services/parser/handshake_parser.dart';

import '../handshake_test_helpers.dart';

HandshakeCubit buildCubit({
  FakeHandshakeService? service,
  FakeHandshakeHistoryService? history,
  Duration elapsedTick = const Duration(seconds: 1),
  Duration closeTimeout = const Duration(seconds: 10),
  String Function()? idGenerator,
  DateTime Function()? clock,
  FakeLoadNetworkActivityUseCase? networkActivity,
}) {
  return HandshakeCubit(
    service: service ?? FakeHandshakeService(),
    historyService: history ?? FakeHandshakeHistoryService(),
    parser: const HandshakeParser(),
    networkActivityUseCase: networkActivity ?? FakeLoadNetworkActivityUseCase(),
    elapsedTick: elapsedTick,
    closeTimeout: closeTimeout,
    captureIdGenerator: idGenerator,
    clock: clock,
  );
}

Future<HandshakeCubit> initializedCubit({
  FakeHandshakeService? service,
  FakeHandshakeHistoryService? history,
  Duration elapsedTick = const Duration(seconds: 1),
  Duration closeTimeout = const Duration(seconds: 10),
  String Function()? idGenerator,
  DateTime Function()? clock,
  FakeLoadNetworkActivityUseCase? networkActivity,
}) async {
  final cubit = buildCubit(
    service: service,
    history: history,
    elapsedTick: elapsedTick,
    closeTimeout: closeTimeout,
    idGenerator: idGenerator,
    clock: clock,
    networkActivity: networkActivity,
  );
  await cubit.initialize();
  addTearDown(cubit.close);
  return cubit;
}

HandshakeSession injectionSession(
  FakeProcessHandle handle,
  HandshakeInjectionStatusNotifier status,
) => HandshakeSession(
  pcapngPath: '/tmp/capture.pcapng',
  hashPath: '/tmp/capture.hc22000',
  stdoutLines: handle.stdoutLines,
  stderrLines: handle.stderrLines,
  exitCode: handle.exitCode,
  stop: handle.kill,
  injectionStatus: status,
);

const scanLine = ' 6|08:43:02|08:43:02| -45|aabbccddeeff|MiRed';
const captureLine = '14:22:01 M12   aabbccddeeff 112233445566 MiRed';
const targetCaptureLine = '14:22:01 M12   112233445566 aabbccddeeff MiRed';
const completeLine = '14:22:02 M123  aabbccddeeff 112233445566 MiRed';
const pmkidLine = '14:22:03 PMKID aabbccddeeff 112233445566 MiRed';

void main() {
  group('initialize', () {
    test(
      'selects a monitor-capable interface and exposes the version',
      () async {
        final service = FakeHandshakeService()
          ..interfacesOutput = const ListWirelessInterfacesSuccess([
            WirelessInterface(name: 'wlan0', type: 'managed'),
            defaultInterface,
          ]);
        final cubit = await initializedCubit(service: service);
        expect(cubit.state.environmentKnown, isTrue);
        expect(cubit.state.toolInfo?.hcx?.version, HcxVersion.v7);
        expect(cubit.state.isRoot, isTrue);
        expect(cubit.state.config.interfaceName, 'wlan1');
        expect(cubit.state.interfaces, hasLength(2));
        expect(cubit.state.interfacesLoading, isFalse);
      },
    );

    test('loads the network activity index once on initialize', () async {
      final activity = FakeLoadNetworkActivityUseCase();
      final cubit = await initializedCubit(networkActivity: activity);
      expect(activity.calls, 1);
      expect(cubit.state.networkActivity.isEmpty, isTrue);
    });

    test('reports an environment without capture backends', () async {
      final service = FakeHandshakeService()
        ..environmentOutput = const CheckHandshakeEnvironmentSuccess(
          toolInfo: noneToolInfo,
          isRoot: true,
        );
      final cubit = await initializedCubit(service: service);
      expect(cubit.state.backend, isNull);
      expect(cubit.state.environmentError, contains('herramientas'));
      expect(cubit.state.canGoNext, isFalse);
    });

    test('surfaces environment and interface failures', () async {
      final service = FakeHandshakeService()
        ..environmentOutput = const CheckHandshakeEnvironmentFailed(
          CouldNotExecute('hcxdumptool_not_found'),
        )
        ..interfacesOutput = const ListWirelessInterfacesFailed(
          CouldNotExecute('wireless_interfaces_failed'),
        );
      final cubit = await initializedCubit(service: service);
      expect(cubit.state.environmentError, contains('Falta hcxdumptool'));
      expect(cubit.state.toolInfo, isNull);
      expect(cubit.state.interfacesError, contains('interfaces WiFi'));
      expect(cubit.state.canGoNext, isFalse);
    });

    test('retries the environment and refreshes interfaces', () async {
      final service = FakeHandshakeService()
        ..environmentOutput = const CheckHandshakeEnvironmentFailed(
          GenericError(),
        )
        ..interfacesOutput = const ListWirelessInterfacesFailed(GenericError());
      final cubit = await initializedCubit(service: service);
      expect(cubit.state.environmentError, isNotNull);

      service.environmentOutput = const CheckHandshakeEnvironmentSuccess(
        toolInfo: defaultToolInfo,
        isRoot: false,
      );
      service.interfacesOutput = const ListWirelessInterfacesSuccess([
        defaultInterface,
      ]);
      await cubit.retryEnvironment();
      expect(cubit.state.environmentError, isNull);
      expect(cubit.state.privilegeWarning, isNotNull);
      expect(cubit.state.interfaces, hasLength(1));

      service.interfacesOutput = const ListWirelessInterfacesSuccess([]);
      await cubit.refreshInterfaces();
      expect(cubit.state.interfaces, isEmpty);
      await cubit.refreshInterfaces();
    });

    test(
      'keeps the current interface and falls back to the first one',
      () async {
        final service = FakeHandshakeService()
          ..interfacesOutput = const ListWirelessInterfacesSuccess([
            WirelessInterface(name: 'wlan0', type: 'managed'),
          ]);
        final cubit = await initializedCubit(service: service);
        expect(cubit.state.config.interfaceName, 'wlan0');
        service.interfacesOutput = const ListWirelessInterfacesSuccess([
          WirelessInterface(name: 'wlan0', type: 'managed'),
          WirelessInterface(name: 'wlan2', type: 'managed'),
        ]);
        await cubit.refreshInterfaces();
        expect(cubit.state.config.interfaceName, 'wlan0');
        service.interfacesOutput = const ListWirelessInterfacesSuccess([
          WirelessInterface(name: 'wlan2', type: 'managed'),
        ]);
        await cubit.refreshInterfaces();
        expect(cubit.state.config.interfaceName, 'wlan2');
      },
    );
  });

  group('configuration', () {
    test(
      'rebuilds the preview and clears the target on interface change',
      () async {
        final cubit = await initializedCubit();
        cubit.selectAccessPoint(
          const WifiAccessPoint(
            bssid: 'aa:bb:cc:dd:ee:ff',
            ssid: 'MiRed',
            channel: 6,
            frequencyMhz: 2437,
            signalDbm: -45,
          ),
        );
        expect(cubit.state.config.target, isNotNull);
        expect(cubit.state.command, isNotNull);
        expect(cubit.state.command!.display, contains('/tmp/dry_devil'));

        cubit.selectInterface('wlan9');
        expect(cubit.state.config.interfaceName, 'wlan9');
        expect(cubit.state.config.target, isNull);
        expect(cubit.state.command, isNotNull);
        expect(cubit.state.command!.display, contains('wlan9'));
        expect(cubit.state.accessPoints, isEmpty);
      },
    );

    test('applies every option through updateConfig', () async {
      final cubit = await initializedCubit();
      cubit.updateConfig(cubit.state.config.copyWith(interfaceName: 'wlan1'));
      cubit.setPassive(false);
      expect(cubit.state.config.passive, isFalse);
      cubit.setStopAfterFirstHandshake(false);
      expect(cubit.state.config.stopAfterFirstHandshake, isFalse);
      cubit.setDurationMinutes(-5);
      expect(cubit.state.config.durationMinutes, 0);
      cubit.setDurationMinutes(500);
      expect(cubit.state.config.durationMinutes, 120);
      cubit.setBand(HandshakeBand.only24);
      expect(cubit.state.config.band, HandshakeBand.only24);
    });

    test('navigates by stopping a running scan', () async {
      final cubit = await initializedCubit();
      expect(cubit.state.hasPrevious, isFalse);
      cubit.previousStep();
      expect(cubit.state.step, HandshakeStep.adapter);

      cubit.nextStep();
      expect(cubit.state.step, HandshakeStep.target);
      expect(cubit.state.scanning, isTrue);
      expect(cubit.state.canGoNext, isTrue);
      cubit.goToStep(HandshakeStep.confirm);
      expect(cubit.state.step, HandshakeStep.confirm);
      expect(cubit.state.scanning, isFalse);

      await cubit.close();
    });

    test('toggles a multi-target selection and clears it', () async {
      final cubit = await initializedCubit();
      expect(cubit.state.config.targets, isEmpty);
      expect(cubit.isTargetSelected(targetAccessPoint.bssid), isFalse);

      cubit.selectAccessPoint(targetAccessPoint);
      expect(cubit.state.config.targets, [targetAccessPoint]);
      expect(cubit.state.config.target, targetAccessPoint);
      expect(cubit.isTargetSelected(targetAccessPoint.bssid), isTrue);
      // Elegir la primera red habilita el auto-stop.
      expect(cubit.state.config.stopAfterFirstHandshake, isTrue);

      // Un toggle manual a false se respeta al agregar otra red.
      cubit.setStopAfterFirstHandshake(false);
      cubit.selectAccessPoint(secondTargetAccessPoint);
      expect(cubit.state.config.stopAfterFirstHandshake, isFalse);
      expect(cubit.state.config.targets, [
        targetAccessPoint,
        secondTargetAccessPoint,
      ]);
      expect(cubit.state.config.target, isNull);
      expect(cubit.state.command, isNotNull);

      cubit.selectAccessPoint(targetAccessPoint);
      expect(cubit.state.config.targets, [secondTargetAccessPoint]);
      expect(cubit.isTargetSelected(targetAccessPoint.bssid), isFalse);

      cubit.clearTargets();
      expect(cubit.state.config.targets, isEmpty);
      expect(cubit.state.config.hasTarget, isFalse);
      expect(cubit.state.command, isNotNull);
    });

    test('clears every target when the interface or backend changes', () async {
      final cubit = await initializedCubit();
      cubit.selectAccessPoint(targetAccessPoint);
      cubit.selectAccessPoint(secondTargetAccessPoint);
      cubit.selectInterface('wlan2');
      expect(cubit.state.config.targets, isEmpty);

      cubit.selectAccessPoint(targetAccessPoint);
      cubit.selectBackend(HandshakeBackend.airmon);
      expect(cubit.state.config.targets, isEmpty);
    });

    test(
      'builds a global command and allows execution without targets',
      () async {
        final cubit = await initializedCubit();
        expect(cubit.state.config.targets, isEmpty);
        expect(cubit.state.command, isNotNull);
        expect(cubit.state.command!.display, contains('wlan1'));

        cubit.goToStep(HandshakeStep.confirm);
        expect(cubit.state.step, HandshakeStep.confirm);
        expect(cubit.state.canExecute, isTrue);
      },
    );
  });

  group('backend selection', () {
    test('switches only to available backends and clears the target', () async {
      final cubit = await initializedCubit();
      cubit.selectAccessPoint(
        const WifiAccessPoint(
          bssid: 'aa:bb:cc:dd:ee:ff',
          ssid: 'MiRed',
          channel: 6,
          frequencyMhz: 2437,
          signalDbm: -45,
        ),
      );
      expect(cubit.state.config.target, isNotNull);

      cubit.selectBackend(HandshakeBackend.airmon);
      expect(cubit.state.backend, HandshakeBackend.airmon);
      expect(cubit.state.config.target, isNull);
      expect(cubit.state.accessPoints, isEmpty);

      cubit.selectBackend(HandshakeBackend.hcx6);
      expect(cubit.state.backend, HandshakeBackend.airmon);
      cubit.selectBackend(HandshakeBackend.airmon);
      expect(cubit.state.backend, HandshakeBackend.airmon);
    });

    test('ignores backend changes while capturing', () async {
      final handle = FakeProcessHandle();
      final service = FakeHandshakeService()
        ..captureOutput = StartHandshakeCaptureSuccess(
          captureSessionFrom(handle),
        );
      final cubit = await initializedCubit(service: service);
      cubit.selectAccessPoint(
        const WifiAccessPoint(
          bssid: 'aa:bb:cc:dd:ee:ff',
          ssid: 'MiRed',
          channel: 6,
          frequencyMhz: 2437,
          signalDbm: -45,
        ),
      );
      cubit.goToStep(HandshakeStep.confirm);
      await cubit.start();
      expect(cubit.state.phase, HandshakePhase.capturing);
      cubit.selectBackend(HandshakeBackend.airmon);
      expect(cubit.state.backend, HandshakeBackend.hcx7);
      handle.finish(0);
      await pumpEventQueue();
      await cubit.close();
    });

    test('seeds access points from an airmon scan', () async {
      final handle = FakeProcessHandle();
      final points = List<WifiAccessPoint>.generate(
        101,
        (index) => WifiAccessPoint(
          bssid: '00:00:00:00:00:${index.toRadixString(16).padLeft(2, '0')}',
          ssid: 'Red$index',
          channel: 6,
          frequencyMhz: 2437,
          signalDbm: -40 - index,
        ),
      );
      final service = FakeHandshakeService()
        ..scanOutput = ScanAccessPointsSuccess(
          scanSessionFrom(
            handle,
            accessPoints: points,
            mode: WirelessInterfaceMode.managed,
          ),
        );
      final cubit = await initializedCubit(service: service);
      cubit.selectBackend(HandshakeBackend.airmon);
      unawaited(cubit.startScan());
      await pumpEventQueue();
      expect(cubit.state.accessPoints, hasLength(100));
      expect(cubit.state.interfaceMode, WirelessInterfaceMode.managed);
      await handle.finish(0);
      await pumpEventQueue();
      await cubit.close();
    });

    test('parses nmcli rows for airmon and keeps scanning', () async {
      final handle = FakeProcessHandle();
      final service = FakeHandshakeService()
        ..scanOutput = ScanAccessPointsSuccess(
          scanSessionFrom(handle, mode: WirelessInterfaceMode.managed),
        );
      final cubit = await initializedCubit(service: service);
      cubit.selectBackend(HandshakeBackend.airmon);
      unawaited(cubit.startScan());
      await pumpEventQueue();
      handle.emitStdout('AA:BB:CC:DD:EE:FF:MiRed:6:70:WPA2');
      await pumpEventQueue();
      expect(cubit.state.accessPoints, hasLength(1));
      expect(cubit.state.accessPoints.single.ssid, 'MiRed');
      expect(cubit.state.scanning, isTrue);
      cubit.stopScan();
      await handle.finish(0);
      await pumpEventQueue();
      await cubit.close();
    });

    test(
      'keeps the airmon continuous scan alive past the stream timeout',
      () async {
        final handle = FakeProcessHandle();
        final service = FakeHandshakeService()
          ..scanOutput = ScanAccessPointsSuccess(
            scanSessionFrom(handle, mode: WirelessInterfaceMode.managed),
          );
        final cubit = await initializedCubit(service: service);
        cubit.selectBackend(HandshakeBackend.airmon);
        unawaited(cubit.startScan());
        await pumpEventQueue();
        await Future<void>.delayed(const Duration(milliseconds: 2500));
        expect(cubit.state.scanning, isTrue);
        expect(handle.killCalls, 0);
        handle.emitStdout(r'AA\:BB\:CC\:DD\:EE\:FF:MiRed:6:70:WPA2');
        await pumpEventQueue();
        expect(cubit.state.accessPoints, hasLength(1));
        cubit.stopScan();
        await handle.finish(0);
        await pumpEventQueue();
        expect(cubit.state.scanning, isFalse);
        await cubit.close();
      },
    );

    test('stops a scan that resolves after the cubit is closed', () async {
      final handle = FakeProcessHandle();
      final service = FakeHandshakeService()
        ..scanCompleter = Completer<ScanAccessPointsOutput>();
      final cubit = await initializedCubit(service: service);
      cubit.selectBackend(HandshakeBackend.airmon);
      unawaited(cubit.startScan());
      await pumpEventQueue();
      await cubit.close();
      service.scanCompleter!.complete(
        ScanAccessPointsSuccess(
          scanSessionFrom(handle, mode: WirelessInterfaceMode.managed),
        ),
      );
      await pumpEventQueue();
      expect(handle.killCalls, 1);
    });

    test('deduplicates repeated airodump AP and client rows', () async {
      final handle = FakeProcessHandle();
      final service = FakeHandshakeService()
        ..captureOutput = StartHandshakeCaptureSuccess(
          captureSessionFrom(handle, monitorInterface: 'wlan1mon'),
        );
      final cubit = await initializedCubit(service: service);
      cubit.selectBackend(HandshakeBackend.airmon);
      cubit.selectAccessPoint(targetAccessPoint);
      cubit.goToStep(HandshakeStep.confirm);
      await cubit.start();
      const apRow =
          'AA:BB:CC:DD:EE:FF  -45       10        0    0   6  130   '
          'WPA2 CCMP   PSK  MiRed';
      const clientRow =
          'AA:BB:CC:DD:EE:FF  11:22:33:44:55:66  -45    1e- 54      0       10';
      handle.emitStdout(apRow);
      handle.emitStdout(apRow);
      handle.emitStdout(clientRow);
      handle.emitStdout(clientRow);
      await pumpEventQueue();
      expect(
        cubit.state.events.where(
          (event) => event.kind == HandshakeEventKind.accessPoint,
        ),
        hasLength(1),
      );
      expect(
        cubit.state.events.where(
          (event) => event.kind == HandshakeEventKind.client,
        ),
        hasLength(1),
      );
      expect(cubit.state.stats.accessPoints, 1);
      expect(cubit.state.stats.clients, 1);
      await handle.finish(0);
      await pumpEventQueue();
      await cubit.close();
    });

    test('parses an airmon handshake event during capture', () async {
      final handle = FakeProcessHandle();
      final service = FakeHandshakeService()
        ..captureOutput = StartHandshakeCaptureSuccess(
          captureSessionFrom(handle, monitorInterface: 'wlan1mon'),
        );
      final cubit = await initializedCubit(service: service);
      cubit.selectBackend(HandshakeBackend.airmon);
      cubit.selectAccessPoint(
        const WifiAccessPoint(
          bssid: 'aa:bb:cc:dd:ee:ff',
          ssid: 'MiRed',
          channel: 6,
          frequencyMhz: 2437,
          signalDbm: -45,
        ),
      );
      cubit.goToStep(HandshakeStep.confirm);
      await cubit.start();
      handle.emitStdout('WPA handshake: AA:BB:CC:DD:EE:FF');
      await pumpEventQueue();
      expect(cubit.state.stats.complete, 1);
      await handle.finish(0);
      await pumpEventQueue();
      await cubit.close();
    });
  });

  group('discovery', () {
    test('parses, deduplicates and sorts access points', () async {
      final handle = FakeProcessHandle();
      final service = FakeHandshakeService()
        ..scanOutput = ScanAccessPointsSuccess(scanSessionFrom(handle));
      final cubit = await initializedCubit(service: service);
      final future = cubit.startScan();
      await pumpEventQueue();
      handle.emitStdout(scanLine);
      handle.emitStdout(' 1|08:44:02|08:44:02| -80|aabbccddeeff|MiRed');
      handle.emitStdout(' 6|08:44:03|08:44:03| -45|aabbccddeeff|MiRed');
      handle.emitStdout(' 11|08:44:04|08:44:04| -60|112233445566|Otra');
      handle.emitStdout('basura');
      handle.emitStderr('failed to set monitor mode');
      await pumpEventQueue();
      expect(cubit.state.accessPoints, hasLength(2));
      expect(cubit.state.accessPoints.first.ssid, 'MiRed');
      expect(cubit.state.accessPoints.first.signalDbm, -45);

      await handle.finish(0);
      await pumpEventQueue();
      await future;
      await pumpEventQueue();
      expect(cubit.state.scanning, isFalse);
      expect(cubit.state.scanError, contains('monitor mode'));
    });

    test('keeps the AP list when the user stops the scan', () async {
      final handle = FakeProcessHandle();
      final service = FakeHandshakeService()
        ..scanOutput = ScanAccessPointsSuccess(scanSessionFrom(handle));
      final cubit = await initializedCubit(service: service);
      unawaited(cubit.startScan());
      await pumpEventQueue();
      handle.emitStdout(scanLine);
      await pumpEventQueue();
      cubit.stopScan();
      expect(handle.killCalls, 1);
      cubit.stopScan();
      await handle.finish(130);
      await pumpEventQueue();
      expect(cubit.state.scanning, isFalse);
      expect(cubit.state.scanError, isNull);
      expect(cubit.state.accessPoints, hasLength(1));
    });

    test('reports empty scans, failures and missing interface', () async {
      final handle = FakeProcessHandle();
      final service = FakeHandshakeService()
        ..scanOutput = ScanAccessPointsSuccess(scanSessionFrom(handle));
      final cubit = await initializedCubit(service: service);
      unawaited(cubit.startScan());
      await pumpEventQueue();
      // The discovery ends when the process exits, not on a timer.
      expect(cubit.state.scanning, isTrue);
      expect(handle.killCalls, 0);
      await handle.finish(0);
      await pumpEventQueue();
      expect(cubit.state.scanning, isFalse);
      expect(cubit.state.scanError, contains('No se detectaron redes'));
      await cubit.close();

      final failing = FakeHandshakeService()
        ..scanOutput = const ScanAccessPointsFailed(
          CouldNotExecute('hcx_scan_start_failed'),
        );
      final cubit2 = await initializedCubit(service: failing);
      await cubit2.startScan();
      expect(cubit2.state.scanError, contains('No se pudo iniciar el escaneo'));
      await cubit2.close();

      final noInterface = await initializedCubit();
      noInterface.selectInterface('');
      await noInterface.startScan();
      expect(noInterface.state.scanning, isFalse);
    });

    test('caps the discovered list at one hundred networks', () async {
      final handle = FakeProcessHandle();
      final service = FakeHandshakeService()
        ..scanOutput = ScanAccessPointsSuccess(scanSessionFrom(handle));
      final cubit = await initializedCubit(service: service);
      unawaited(cubit.startScan());
      await pumpEventQueue();
      for (var index = 0; index < 105; index++) {
        final mac = index.toRadixString(16).padLeft(12, '0');
        handle.emitStdout(' 6|08:43:02|08:43:02| -45|$mac|Red$index');
      }
      await pumpEventQueue();
      expect(cubit.state.accessPoints, hasLength(100));
      await handle.finish(0);
      await pumpEventQueue();
    });

    test('stops a session that arrives after the user cancelled', () async {
      final handle = FakeProcessHandle();
      final completer = Completer<ScanAccessPointsOutput>();
      final service = FakeHandshakeService()..scanCompleter = completer;
      final cubit = await initializedCubit(service: service);
      unawaited(cubit.startScan());
      await pumpEventQueue();
      cubit.stopScan();
      completer.complete(ScanAccessPointsSuccess(scanSessionFrom(handle)));
      await pumpEventQueue();
      expect(handle.killCalls, 1);
      await handle.finish(130);
      await pumpEventQueue();
      await cubit.close();
    });

    test('handles a discovery stream error', () async {
      final handle = FakeProcessHandle();
      final service = FakeHandshakeService()
        ..scanOutput = ScanAccessPointsSuccess(scanSessionFrom(handle));
      final cubit = await initializedCubit(service: service);
      unawaited(cubit.startScan());
      await pumpEventQueue();
      handle.stdoutController.addError(StateError('boom'));
      await handle.finish(0);
      await pumpEventQueue();
      expect(cubit.state.scanning, isFalse);
      await cubit.close();
    });

    test('reports a non-zero discovery exit without networks', () async {
      final handle = FakeProcessHandle();
      final service = FakeHandshakeService()
        ..scanOutput = ScanAccessPointsSuccess(scanSessionFrom(handle));
      final cubit = await initializedCubit(service: service);
      unawaited(cubit.startScan());
      await pumpEventQueue();
      await handle.finish(1);
      await pumpEventQueue();
      expect(cubit.state.scanError, contains('código 1'));
      await cubit.close();
    });

    test('tracks which networks are new across scans', () async {
      final first = FakeProcessHandle();
      final service = FakeHandshakeService()
        ..scanOutput = ScanAccessPointsSuccess(scanSessionFrom(first));
      final cubit = await initializedCubit(service: service);
      unawaited(cubit.startScan());
      await pumpEventQueue();
      first.emitStdout(' 6|08:43:02|08:43:02| -45|aabbccddeeff|MiRed');
      await pumpEventQueue();
      expect(cubit.state.newAccessPointBssids, {'aa:bb:cc:dd:ee:ff'});
      first.emitStdout(' 6|08:43:03|08:43:03| -50|aabbccddeeff|MiRed');
      await pumpEventQueue();
      expect(cubit.state.newAccessPointBssids, {'aa:bb:cc:dd:ee:ff'});
      await first.finish(0);
      await pumpEventQueue();

      final second = FakeProcessHandle();
      service.scanOutput = ScanAccessPointsSuccess(scanSessionFrom(second));
      unawaited(cubit.startScan());
      await pumpEventQueue();
      second.emitStdout(' 6|08:44:02|08:44:02| -45|aabbccddeeff|MiRed');
      second.emitStdout(' 11|08:44:03|08:44:03| -60|112233445566|Nueva');
      await pumpEventQueue();
      expect(cubit.state.newAccessPointBssids, {'11:22:33:44:55:66'});
      await second.finish(0);
      await pumpEventQueue();
      await cubit.close();
    });
  });

  group('managed mode', () {
    test('restores the adapter and reports the previous mode', () async {
      final service = FakeHandshakeService();
      final cubit = await initializedCubit(service: service);
      await cubit.reconnectInterface();
      expect(service.restoreCalls, 1);
      expect(service.lastRestoreInput?.interfaceName, 'wlan1');
      expect(cubit.state.managementMessage, contains('modo gestionado'));
      expect(service.interfaceCalls, 2);

      service.restoreOutput = const RestoreManagedInterfaceSuccess(
        InterfaceRestoreResult(wasMonitor: false),
      );
      await cubit.reconnectInterface();
      expect(cubit.state.managementMessage, contains('ya estaba'));

      service.restoreOutput = const RestoreManagedInterfaceFailed(
        CouldNotExecute('interface_restore_failed'),
      );
      await cubit.reconnectInterface();
      expect(cubit.state.managementMessage, contains('modo gestionado'));
      await cubit.close();
    });

    test('ignores reconnection while capturing or after closing', () async {
      final handle = FakeProcessHandle();
      final service = FakeHandshakeService()
        ..captureOutput = StartHandshakeCaptureSuccess(
          captureSessionFrom(handle),
        );
      final cubit = await initializedCubit(service: service);
      cubit.selectAccessPoint(
        const WifiAccessPoint(
          bssid: 'aa:bb:cc:dd:ee:ff',
          ssid: 'MiRed',
          channel: 6,
          frequencyMhz: 2437,
          signalDbm: -45,
        ),
      );
      cubit.goToStep(HandshakeStep.confirm);
      await cubit.start();
      await cubit.reconnectInterface();
      expect(service.restoreCalls, 0);
      cubit.stop();
      await handle.finish(0);
      await pumpEventQueue();
      await cubit.close();

      final pending = FakeHandshakeService()
        ..restoreCompleter = Completer<RestoreManagedInterfaceOutput>();
      final pendingCubit = await initializedCubit(service: pending);
      final future = pendingCubit.reconnectInterface();
      await pumpEventQueue();
      await pendingCubit.close();
      pending.restoreCompleter!.complete(
        const RestoreManagedInterfaceSuccess(
          InterfaceRestoreResult(wasMonitor: true),
        ),
      );
      await future;
    });

    test('does nothing without an interface', () async {
      final service = FakeHandshakeService()
        ..interfacesOutput = const ListWirelessInterfacesSuccess([]);
      final cubit = await initializedCubit(service: service);
      await cubit.reconnectInterface();
      expect(service.restoreCalls, 0);
      await cubit.close();
    });

    test('does not restore the interface during a discovery', () async {
      final handle = FakeProcessHandle();
      final service = FakeHandshakeService()
        ..scanOutput = ScanAccessPointsSuccess(scanSessionFrom(handle));
      final cubit = await initializedCubit(service: service);
      unawaited(cubit.startScan());
      await pumpEventQueue();
      await cubit.reconnectInterface();
      expect(service.restoreCalls, 0);
      cubit.stopScan();
      await handle.finish(0);
      await pumpEventQueue();
      await cubit.close();
    });
  });

  group('capture lifecycle', () {
    test(
      'streams readable events and auto-stops on a complete handshake',
      () async {
        final handle = FakeProcessHandle();
        final service = FakeHandshakeService()
          ..captureOutput = StartHandshakeCaptureSuccess(
            captureSessionFrom(handle),
          );
        final history = FakeHandshakeHistoryService();
        final cubit = await initializedCubit(
          service: service,
          history: history,
        );
        cubit.selectAccessPoint(
          const WifiAccessPoint(
            bssid: 'aa:bb:cc:dd:ee:ff',
            ssid: 'MiRed',
            channel: 6,
            frequencyMhz: 2437,
            signalDbm: -45,
          ),
        );
        cubit.setStopAfterFirstHandshake(true);
        cubit.nextStep();
        await pumpEventQueue();
        cubit.nextStep();
        expect(cubit.state.step, HandshakeStep.options);
        cubit.nextStep();
        expect(cubit.state.step, HandshakeStep.confirm);
        expect(cubit.state.canGoNext, isFalse);
        expect(cubit.state.canExecute, isTrue);

        await cubit.start();
        expect(cubit.state.phase, HandshakePhase.capturing);
        expect(cubit.state.hashPath, '/tmp/capture.hc22000');
        expect(cubit.state.capturePath, '/tmp/capture.pcapng');
        // M1+M2 is already a usable handshake; it must stop the session
        // without waiting for M3, but only because it belongs to the target.
        handle.emitStdout(targetCaptureLine);
        await pumpEventQueue();
        expect(cubit.state.phase, HandshakePhase.finishing);
        expect(cubit.state.events, hasLength(1));
        expect(cubit.state.stats.eapol, 1);
        expect(cubit.state.stats.complete, 1);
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
        await pumpEventQueue();
        expect(cubit.state.phase, HandshakePhase.finished);
        expect(cubit.state.outcome, HandshakeOutcome.completed);
        expect(cubit.state.autoStopped, isTrue);
        expect(cubit.state.conversion?.hashCount, 1);
        expect(cubit.state.historySaved, isTrue);
        expect(history.saveCalls, 1);
        final record = history.lastSaveInput!.record;
        expect(record.targetSsid, 'MiRed');
        expect(record.hashCount, 1);
        expect(record.hashPath, '/tmp/capture.hc22000');
      },
    );

    test('notifies a live airmon hash and auto-stops the capture', () async {
      final handle = FakeProcessHandle();
      final live = StreamController<HandshakeConversion>();
      addTearDown(() async {
        if (!live.isClosed) await live.close();
      });
      final service = FakeHandshakeService()
        ..captureOutput = StartHandshakeCaptureSuccess(
          captureSessionFrom(handle, liveHashes: live.stream),
        );
      final cubit = await initializedCubit(service: service);
      cubit.selectAccessPoint(targetAccessPoint);
      cubit.setStopAfterFirstHandshake(true);
      cubit.goToStep(HandshakeStep.confirm);
      await cubit.start();
      expect(cubit.state.phase, HandshakePhase.capturing);

      live.add(
        const HandshakeConversion(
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
      await pumpEventQueue();

      expect(
        cubit.state.events.any((event) => event.text.contains('en vivo')),
        isTrue,
      );
      expect(cubit.state.stats.eapol, 1);
      expect(cubit.state.autoStopped, isTrue);
      expect(cubit.state.phase, HandshakePhase.finishing);
      expect(handle.killCalls, 1);

      await live.close();
      await handle.finish(0);
      await pumpEventQueue();
      expect(cubit.state.phase, HandshakePhase.finished);
    });

    test('a global capture never auto-stops on a live hash', () async {
      final handle = FakeProcessHandle();
      final live = StreamController<HandshakeConversion>();
      addTearDown(() async {
        if (!live.isClosed) await live.close();
      });
      final service = FakeHandshakeService()
        ..captureOutput = StartHandshakeCaptureSuccess(
          captureSessionFrom(handle, liveHashes: live.stream),
        );
      final cubit = await initializedCubit(service: service);
      cubit.setStopAfterFirstHandshake(true);
      expect(cubit.state.config.stopAfterFirstHandshake, isFalse);
      cubit.goToStep(HandshakeStep.confirm);
      await cubit.start();
      expect(cubit.state.phase, HandshakePhase.capturing);

      live.add(
        const HandshakeConversion(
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
      await pumpEventQueue();

      expect(cubit.state.phase, HandshakePhase.capturing);
      expect(cubit.state.autoStopped, isFalse);
      expect(cubit.state.stats.eapol, 1);
      expect(handle.killCalls, 0);

      cubit.stop();
      expect(handle.killCalls, 1);
      await live.close();
      await handle.finish(0);
      await pumpEventQueue();
    });

    test(
      'a multi-target capture waits until every target has a handshake',
      () async {
        final handle = FakeProcessHandle();
        final service = FakeHandshakeService()
          ..captureOutput = StartHandshakeCaptureSuccess(
            captureSessionFrom(handle),
          );
        final cubit = await initializedCubit(service: service);
        cubit.selectAccessPoint(targetAccessPoint);
        cubit.selectAccessPoint(secondTargetAccessPoint);
        cubit.setStopAfterFirstHandshake(true);
        cubit.goToStep(HandshakeStep.confirm);
        await cubit.start();
        expect(cubit.state.phase, HandshakePhase.capturing);

        handle.emitStdout(targetCaptureLine);
        await pumpEventQueue();
        expect(cubit.state.phase, HandshakePhase.capturing);
        expect(cubit.state.autoStopped, isFalse);
        expect(handle.killCalls, 0);

        handle.emitStdout('14:22:02 M12   112233445566 aabbccddee02 MiRed 5G');
        await pumpEventQueue();
        expect(cubit.state.phase, HandshakePhase.finishing);
        expect(cubit.state.autoStopped, isTrue);
        expect(handle.killCalls, 1);

        await handle.finish(0);
        await pumpEventQueue();
      },
    );

    test('keeps capturing past the old two-second stream timeout', () async {
      final handle = FakeProcessHandle();
      final service = FakeHandshakeService()
        ..captureOutput = StartHandshakeCaptureSuccess(
          captureSessionFrom(handle),
        );
      final cubit = await initializedCubit(service: service);
      cubit.selectAccessPoint(targetAccessPoint);
      cubit.goToStep(HandshakeStep.confirm);
      await cubit.start();
      expect(cubit.state.phase, HandshakePhase.capturing);

      await Future<void>.delayed(const Duration(milliseconds: 2500));
      expect(cubit.state.phase, HandshakePhase.capturing);
      expect(handle.killCalls, 0);

      cubit.stop();
      expect(cubit.state.phase, HandshakePhase.finishing);
      await handle.finish(0);
      await pumpEventQueue();
      expect(cubit.state.phase, HandshakePhase.finished);
      await cubit.close();
    });

    test('counts unique APs/clients and caps the event list', () async {
      final handle = FakeProcessHandle();
      final service = FakeHandshakeService()
        ..captureOutput = StartHandshakeCaptureSuccess(
          captureSessionFrom(handle),
        );
      final cubit = await initializedCubit(service: service);
      cubit.setStopAfterFirstHandshake(false);
      cubit.selectAccessPoint(
        const WifiAccessPoint(
          bssid: 'aa:bb:cc:dd:ee:ff',
          ssid: 'MiRed',
          channel: 6,
          frequencyMhz: 2437,
          signalDbm: -45,
        ),
      );
      cubit.nextStep();
      await pumpEventQueue();
      cubit.nextStep();
      cubit.nextStep();
      await cubit.start();
      handle.emitStdout(captureLine);
      handle.emitStdout(pmkidLine);
      handle.emitStderr('warning: receive timeout');
      await pumpEventQueue();
      expect(cubit.state.stats.accessPoints, 1);
      expect(cubit.state.stats.clients, 1);
      expect(cubit.state.stats.eapol, 1);
      expect(cubit.state.stats.pmkid, 1);
      expect(cubit.state.stats.errors, 0);

      for (var index = 0; index < 205; index++) {
        handle.emitStdout(captureLine);
      }
      await pumpEventQueue();
      expect(cubit.state.events.length, HandshakeCubit.maxEvents);
      expect(cubit.state.eventsTruncated, isTrue);
      expect(cubit.state.stats.eapol, 206);

      cubit.stop();
      expect(cubit.state.phase, HandshakePhase.finishing);
      expect(handle.killCalls, 1);
      await handle.finish(143);
      await pumpEventQueue();
      expect(cubit.state.phase, HandshakePhase.finished);
      expect(cubit.state.outcome, HandshakeOutcome.cancelled);
      expect(cubit.state.autoStopped, isFalse);
      expect(cubit.state.historySaved, isTrue);
    });

    test(
      'maps process failure, conversion failure and history failure',
      () async {
        final handle = FakeProcessHandle();
        final service = FakeHandshakeService()
          ..captureOutput = StartHandshakeCaptureSuccess(
            captureSessionFrom(handle),
          )
          ..finishOutput = const FinishHandshakeCaptureFailed(
            CouldNotExecute('hcx_conversion_failed'),
          );
        final history = FakeHandshakeHistoryService()
          ..saveOutput = const SaveHandshakeCaptureFailed(GenericError());
        final cubit = await initializedCubit(
          service: service,
          history: history,
        );
        cubit.selectAccessPoint(
          const WifiAccessPoint(
            bssid: 'aa:bb:cc:dd:ee:ff',
            ssid: 'MiRed',
            channel: 6,
            frequencyMhz: 2437,
            signalDbm: -45,
          ),
        );
        cubit.setStopAfterFirstHandshake(true);
        cubit.nextStep();
        await pumpEventQueue();
        cubit.nextStep();
        cubit.nextStep();
        await cubit.start();
        await handle.finish(1);
        await pumpEventQueue();
        expect(cubit.state.outcome, HandshakeOutcome.failed);
        expect(cubit.state.conversionError, contains('convertir'));
        expect(cubit.state.historyError, isNotNull);
        expect(history.lastSaveInput!.record.error, isNotNull);
      },
    );

    test('reports a start failure and exposes retry actions', () async {
      final service = FakeHandshakeService()
        ..captureOutput = const StartHandshakeCaptureFailed(
          CouldNotExecute('hcx_capture_start_failed'),
        );
      final cubit = await initializedCubit(service: service);
      cubit.selectAccessPoint(
        const WifiAccessPoint(
          bssid: 'aa:bb:cc:dd:ee:ff',
          ssid: 'MiRed',
          channel: 6,
          frequencyMhz: 2437,
          signalDbm: -45,
        ),
      );
      cubit.nextStep();
      await pumpEventQueue();
      cubit.nextStep();
      cubit.nextStep();
      await cubit.start();
      expect(cubit.state.phase, HandshakePhase.finished);
      expect(cubit.state.outcome, HandshakeOutcome.failed);
      expect(cubit.state.events.single.kind, HandshakeEventKind.error);
      expect(cubit.state.stats.errors, 1);

      cubit.showEvents();
      expect(cubit.state.view, HandshakeResultView.events);
      cubit.showSummary();
      expect(cubit.state.view, HandshakeResultView.summary);
      cubit.edit();
      expect(cubit.state.phase, HandshakePhase.configuring);
      expect(cubit.state.step, HandshakeStep.confirm);
      cubit.newCapture();
      expect(cubit.state.step, HandshakeStep.adapter);
      expect(cubit.state.config.target, isNull);
    });

    test('enforces the duration limit and stops the session', () async {
      var now = DateTime.utc(2026, 1, 1);
      final handle = FakeProcessHandle();
      final service = FakeHandshakeService()
        ..captureOutput = StartHandshakeCaptureSuccess(
          captureSessionFrom(handle),
        );
      final cubit = await initializedCubit(
        service: service,
        elapsedTick: const Duration(milliseconds: 1),
        clock: () => now,
      );
      cubit.selectAccessPoint(
        const WifiAccessPoint(
          bssid: 'aa:bb:cc:dd:ee:ff',
          ssid: 'MiRed',
          channel: 6,
          frequencyMhz: 2437,
          signalDbm: -45,
        ),
      );
      cubit.setDurationMinutes(1);
      cubit.nextStep();
      await pumpEventQueue();
      cubit.nextStep();
      cubit.nextStep();
      await cubit.start();
      now = now.add(const Duration(seconds: 61));
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(cubit.state.phase, HandshakePhase.finishing);
      expect(handle.killCalls, 1);
      await handle.finish(0);
      await pumpEventQueue();
      expect(cubit.state.phase, HandshakePhase.finished);
      expect(cubit.state.outcome, HandshakeOutcome.cancelled);
    });

    test('cancels pending work on close and after editing', () async {
      final handle = FakeProcessHandle();
      final service = FakeHandshakeService()
        ..captureOutput = StartHandshakeCaptureSuccess(
          captureSessionFrom(handle),
        );
      final cubit = await initializedCubit(service: service);
      cubit.selectAccessPoint(
        const WifiAccessPoint(
          bssid: 'aa:bb:cc:dd:ee:ff',
          ssid: 'MiRed',
          channel: 6,
          frequencyMhz: 2437,
          signalDbm: -45,
        ),
      );
      cubit.nextStep();
      await pumpEventQueue();
      cubit.nextStep();
      cubit.nextStep();
      await cubit.start();
      cubit.edit();
      expect(cubit.state.phase, HandshakePhase.configuring);
      expect(handle.killCalls, 1);
      await handle.finish(0);
      await pumpEventQueue();
      // The output grace period expires and the discarded capture is not
      // converted after edit().
      await Future<void>.delayed(const Duration(milliseconds: 2100));
      expect(service.finishCalls, 0);
      expect(cubit.state.phase, HandshakePhase.configuring);
      await cubit.close();
    });

    test('close waits for the capture conversion before disposing', () async {
      final handle = FakeProcessHandle();
      final service = FakeHandshakeService()
        ..captureOutput = StartHandshakeCaptureSuccess(
          captureSessionFrom(handle),
        );
      final history = FakeHandshakeHistoryService();
      final cubit = await initializedCubit(service: service, history: history);
      cubit.selectAccessPoint(
        const WifiAccessPoint(
          bssid: 'aa:bb:cc:dd:ee:ff',
          ssid: 'MiRed',
          channel: 6,
          frequencyMhz: 2437,
          signalDbm: -45,
        ),
      );
      cubit.goToStep(HandshakeStep.confirm);
      await cubit.start();

      final closing = cubit.close();
      await pumpEventQueue();
      expect(handle.killCalls, 1);
      await handle.finish(0);
      await closing;

      expect(service.finishCalls, 1);
      expect(history.saveCalls, 1);
      expect(cubit.state.phase, HandshakePhase.finished);
    });

    test('close gives up after the configured timeout', () async {
      final handle = FakeProcessHandle();
      final service = FakeHandshakeService()
        ..captureOutput = StartHandshakeCaptureSuccess(
          captureSessionFrom(handle),
        );
      final cubit = await initializedCubit(
        service: service,
        closeTimeout: const Duration(milliseconds: 10),
      );
      cubit.selectAccessPoint(
        const WifiAccessPoint(
          bssid: 'aa:bb:cc:dd:ee:ff',
          ssid: 'MiRed',
          channel: 6,
          frequencyMhz: 2437,
          signalDbm: -45,
        ),
      );
      cubit.goToStep(HandshakeStep.confirm);
      await cubit.start();

      await cubit.close();
      expect(service.finishCalls, 0);
      await handle.finish(0);
    });

    test('records a multi-target capture label without filtering', () async {
      final handle = FakeProcessHandle();
      final history = FakeHandshakeHistoryService();
      final service = FakeHandshakeService()
        ..captureOutput = StartHandshakeCaptureSuccess(
          captureSessionFrom(handle),
        );
      final cubit = await initializedCubit(service: service, history: history);
      const first = WifiAccessPoint(
        bssid: 'aa:bb:cc:dd:ee:01',
        ssid: 'Uno',
        channel: 1,
        frequencyMhz: 2412,
        signalDbm: -45,
      );
      const second = WifiAccessPoint(
        bssid: 'aa:bb:cc:dd:ee:02',
        ssid: 'Dos',
        channel: 6,
        frequencyMhz: 2437,
        signalDbm: -60,
      );
      cubit.selectAccessPoint(first);
      cubit.selectAccessPoint(second);
      cubit.goToStep(HandshakeStep.confirm);
      await cubit.start();
      await handle.finish(0);
      await pumpEventQueue();
      final record = history.lastSaveInput!.record;
      expect(record.targetSsid, '2 redes');
      expect(record.targetBssid, isNull);
      expect(record.channel, isNull);
      await cubit.close();
    });

    test('ignores capture input without a runnable environment', () async {
      final service = FakeHandshakeService()
        ..environmentOutput = const CheckHandshakeEnvironmentFailed(
          GenericError(),
        );
      final cubit = await initializedCubit(service: service);
      cubit.selectAccessPoint(
        const WifiAccessPoint(
          bssid: 'aa:bb:cc:dd:ee:ff',
          ssid: 'MiRed',
          channel: 6,
          frequencyMhz: 2437,
          signalDbm: -45,
        ),
      );
      await cubit.start();
      expect(service.startCalls, 0);
      expect(cubit.state.command, isNull);
    });

    test('handles a capture stream error as a failed run', () async {
      final handle = FakeProcessHandle();
      final service = FakeHandshakeService()
        ..captureOutput = StartHandshakeCaptureSuccess(
          captureSessionFrom(handle),
        );
      final cubit = await initializedCubit(service: service);
      cubit.selectAccessPoint(
        const WifiAccessPoint(
          bssid: 'aa:bb:cc:dd:ee:ff',
          ssid: 'MiRed',
          channel: 6,
          frequencyMhz: 2437,
          signalDbm: -45,
        ),
      );
      cubit.goToStep(HandshakeStep.confirm);
      await cubit.start();
      service.finishOutput = const FinishHandshakeCaptureSuccess(
        HandshakeConversion.empty(),
      );
      handle.stdoutController.addError(StateError('stdout boom'));
      handle.stderrController.addError(StateError('stderr boom'));
      await handle.finish(0);
      await pumpEventQueue();
      expect(cubit.state.outcome, HandshakeOutcome.failed);
      expect(cubit.state.phase, HandshakePhase.finished);
      await cubit.close();
    });

    test('handles an exit-code future error as a failed run', () async {
      final handle = FakeProcessHandle();
      final service = FakeHandshakeService()
        ..captureOutput = StartHandshakeCaptureSuccess(
          captureSessionFrom(handle),
        );
      final cubit = await initializedCubit(service: service);
      cubit.selectAccessPoint(targetAccessPoint);
      cubit.goToStep(HandshakeStep.confirm);
      await cubit.start();
      await handle.stdoutController.close();
      await handle.stderrController.close();
      handle.exitCompleter.completeError(StateError('exit boom'));
      await pumpEventQueue();
      expect(cubit.state.outcome, HandshakeOutcome.failed);
      expect(cubit.state.phase, HandshakePhase.finished);
      await cubit.close();
    });

    test('ignores a capture that starts after the cubit is closed', () async {
      final handle = FakeProcessHandle();
      final completer = Completer<StartHandshakeCaptureOutput>();
      final service = FakeHandshakeService()..captureCompleter = completer;
      final cubit = await initializedCubit(service: service);
      cubit.selectAccessPoint(
        const WifiAccessPoint(
          bssid: 'aa:bb:cc:dd:ee:ff',
          ssid: 'MiRed',
          channel: 6,
          frequencyMhz: 2437,
          signalDbm: -45,
        ),
      );
      cubit.goToStep(HandshakeStep.confirm);
      final start = cubit.start();
      await pumpEventQueue();
      await cubit.close();
      completer.complete(
        StartHandshakeCaptureSuccess(captureSessionFrom(handle)),
      );
      await start;
      expect(cubit.state.phase, HandshakePhase.configuring);
      await handle.finish(0);
    });
  });

  group('injection status', () {
    test(
      'publishes phases, warns once and clears when the capture ends',
      () async {
        final handle = FakeProcessHandle();
        final notifier = HandshakeInjectionStatusNotifier(
          const HandshakeInjectionStatus(
            phase: HandshakeInjectionPhase.testing,
            message: 'Probando deauth',
          ),
        );
        addTearDown(notifier.dispose);
        final service = FakeHandshakeService()
          ..captureOutput = StartHandshakeCaptureSuccess(
            injectionSession(handle, notifier),
          );
        final cubit = await initializedCubit(service: service);
        cubit.selectAccessPoint(targetAccessPoint);
        cubit.goToStep(HandshakeStep.confirm);
        await cubit.start();

        expect(
          cubit.state.injectionStatus?.phase,
          HandshakeInjectionPhase.testing,
        );
        expect(cubit.state.events, isEmpty);

        notifier.value = const HandshakeInjectionStatus(
          phase: HandshakeInjectionPhase.retrying,
          message: 'Reintentando deauth (1/3)',
        );
        await pumpEventQueue();
        expect(
          cubit.state.injectionStatus?.phase,
          HandshakeInjectionPhase.retrying,
        );
        expect(cubit.state.events, hasLength(1));
        expect(cubit.state.events.single.kind, HandshakeEventKind.warning);

        // Un cambio de metadatos con la misma fase/mensaje no vuelve a volcar
        // el aviso en la consola.
        notifier.value = const HandshakeInjectionStatus(
          phase: HandshakeInjectionPhase.retrying,
          message: 'Reintentando deauth (1/3)',
          attempt: 1,
        );
        await pumpEventQueue();
        expect(cubit.state.events, hasLength(1));

        notifier.value = const HandshakeInjectionStatus(
          phase: HandshakeInjectionPhase.passive,
          message: 'Sin deauth, captura pasiva',
        );
        await pumpEventQueue();
        expect(
          cubit.state.injectionStatus?.phase,
          HandshakeInjectionPhase.passive,
        );
        expect(cubit.state.events.last.kind, HandshakeEventKind.warning);
        expect(
          cubit.state.events.where(
            (event) => event.kind == HandshakeEventKind.warning,
          ),
          hasLength(2),
        );

        notifier.value = const HandshakeInjectionStatus(
          phase: HandshakeInjectionPhase.active,
          message: 'Deauth activo',
        );
        await pumpEventQueue();
        expect(
          cubit.state.injectionStatus?.phase,
          HandshakeInjectionPhase.active,
        );
        expect(
          cubit.state.events.where(
            (event) => event.kind == HandshakeEventKind.warning,
          ),
          hasLength(2),
        );

        notifier.value = const HandshakeInjectionStatus(
          phase: HandshakeInjectionPhase.unavailable,
          message: 'No se pudo inyectar',
        );
        await pumpEventQueue();
        expect(cubit.state.events.last.kind, HandshakeEventKind.error);

        await handle.finish(0);
        await pumpEventQueue();
        expect(cubit.state.phase, HandshakePhase.finished);
        expect(cubit.state.injectionStatus, isNull);

        final eventsAfterExit = cubit.state.events.length;
        notifier.value = const HandshakeInjectionStatus(
          phase: HandshakeInjectionPhase.passive,
          message: 'Sin deauth, captura pasiva',
        );
        await pumpEventQueue();
        expect(cubit.state.injectionStatus, isNull);
        expect(cubit.state.events, hasLength(eventsAfterExit));
        await cubit.close();
      },
    );

    test('removes the listener when the capture is discarded', () async {
      final handle = FakeProcessHandle();
      final notifier = HandshakeInjectionStatusNotifier(
        const HandshakeInjectionStatus(
          phase: HandshakeInjectionPhase.active,
          message: 'Deauth activo',
        ),
      );
      addTearDown(notifier.dispose);
      final service = FakeHandshakeService()
        ..captureOutput = StartHandshakeCaptureSuccess(
          injectionSession(handle, notifier),
        );
      final cubit = await initializedCubit(service: service);
      cubit.selectAccessPoint(targetAccessPoint);
      cubit.goToStep(HandshakeStep.confirm);
      await cubit.start();
      expect(
        cubit.state.injectionStatus?.phase,
        HandshakeInjectionPhase.active,
      );

      cubit.edit();
      expect(cubit.state.phase, HandshakePhase.configuring);
      expect(cubit.state.injectionStatus, isNull);
      expect(cubit.state.events, isEmpty);

      notifier.value = const HandshakeInjectionStatus(
        phase: HandshakeInjectionPhase.passive,
        message: 'Sin deauth, captura pasiva',
      );
      await pumpEventQueue();
      expect(cubit.state.injectionStatus, isNull);
      expect(cubit.state.events, isEmpty);

      await handle.finish(0);
      await pumpEventQueue();
      await cubit.close();
    });
  });
}
