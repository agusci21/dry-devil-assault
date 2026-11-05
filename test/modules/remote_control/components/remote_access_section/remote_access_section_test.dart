import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/widgets/dd_alert.dart';
import 'package:dry_devil/core/widgets/dd_button.dart';
import 'package:dry_devil/core/widgets/dd_info_row.dart';
import 'package:dry_devil/core/widgets/dd_progress.dart';
import 'package:dry_devil/core/widgets/dd_qr_code.dart';
import 'package:dry_devil/core/widgets/dd_switch.dart';
import 'package:dry_devil/infrastructure/ioc_manager.dart';
import 'package:dry_devil/integrations/injector/injector.dart';
import 'package:dry_devil/integrations/network/i_local_address_source.dart';
import 'package:dry_devil/modules/remote_control/components/remote_access_section/cubit/remote_access_cubit.dart';
import 'package:dry_devil/modules/remote_control/components/remote_access_section/remote_access_section.dart';
import 'package:dry_devil/modules/remote_control/entities/remote_access_config.dart';
import 'package:dry_devil/modules/remote_control/entities/remote_api_status.dart';
import 'package:dry_devil/modules/remote_control/services/remote_access/i_remote_access_service.dart';
import 'package:dry_devil/modules/remote_control/services/remote_access/input_output/read_remote_access/read_remote_access_input.dart';
import 'package:dry_devil/modules/remote_control/services/remote_access/input_output/read_remote_access/read_remote_access_output.dart';
import 'package:dry_devil/modules/remote_control/services/remote_access/input_output/regenerate_token/regenerate_token_input.dart';
import 'package:dry_devil/modules/remote_control/services/remote_access/input_output/regenerate_token/regenerate_token_output.dart';
import 'package:dry_devil/modules/remote_control/services/remote_access/input_output/set_remote_access/set_remote_access_input.dart';
import 'package:dry_devil/modules/remote_control/services/remote_access/input_output/set_remote_access/set_remote_access_output.dart';
import 'package:dry_devil/modules/remote_control/services/remote_access_runtime/i_remote_access_runtime.dart';
import 'package:dry_devil/modules/remote_control/services/remote_access_runtime/input_output/apply/apply_remote_access_input.dart';
import 'package:dry_devil/modules/remote_control/services/remote_access_runtime/input_output/status/remote_api_status_input.dart';
import 'package:dry_devil/modules/remote_control/services/remote_access_runtime/input_output/status/remote_api_status_output.dart';
import 'package:dry_devil/modules/remote_control/services/remote_access_runtime/input_output/stop/stop_remote_access_input.dart';

import '../../../../test_helpers.dart';

const RemoteAccessConfig _off = RemoteAccessConfig();
const RemoteAccessConfig _on = RemoteAccessConfig(
  enabled: true,
  token: 'abcdef123456',
);
const RemoteApiStatus _runningHttp = RemoteApiStatus(
  running: true,
  port: 8766,
  scheme: 'http',
  config: _on,
);

const Key _enabledKey = ValueKey<String>('remote-access-enabled');
const Key _httpsKey = ValueKey<String>('remote-access-https');
const Key _authKey = ValueKey<String>('remote-access-auth');
const Key _regenerateKey = ValueKey<String>('remote-access-regenerate');

final class _FakeRuntime implements IRemoteAccessRuntime {
  RemoteApiStatusOutput statusOutput = const RemoteApiStatusSuccess(
    RemoteApiStatus(),
  );
  RemoteApiStatusOutput? applyOutput;
  RemoteApiStatusOutput stopOutput = const RemoteApiStatusSuccess(
    RemoteApiStatus(),
  );
  Completer<void>? statusGate;
  Completer<void>? applyGate;
  int statusCalls = 0;
  int applyCalls = 0;
  final List<RemoteAccessConfig> applied = <RemoteAccessConfig>[];

  @override
  Future<RemoteApiStatusOutput> status(RemoteApiStatusInput input) async {
    statusCalls++;
    final gate = statusGate;
    if (gate != null) await gate.future;
    return statusOutput;
  }

  @override
  Future<RemoteApiStatusOutput> apply(ApplyRemoteAccessInput input) async {
    applyCalls++;
    applied.add(input.config);
    final gate = applyGate;
    if (gate != null) await gate.future;
    final explicit = applyOutput;
    if (explicit != null) return explicit;
    final config = input.config;
    return RemoteApiStatusSuccess(
      RemoteApiStatus(
        running: config.enabled,
        port: config.enabled
            ? (config.httpsEnabled ? config.httpsPort : config.httpPort)
            : null,
        scheme: config.enabled
            ? (config.httpsEnabled ? 'https' : 'http')
            : null,
        config: config,
      ),
    );
  }

  @override
  Future<RemoteApiStatusOutput> stop(StopRemoteAccessInput input) async =>
      stopOutput;
}

final class _FakeService implements IRemoteAccessService {
  RegenerateTokenOutput regenerateOutput = const RegenerateTokenSuccess(_off);
  Completer<void>? regenerateGate;
  int regenerateCalls = 0;

  @override
  Future<ReadRemoteAccessOutput> read(ReadRemoteAccessInput input) async {
    throw UnimplementedError();
  }

  @override
  Future<SetRemoteAccessOutput> set(SetRemoteAccessInput input) async {
    throw UnimplementedError();
  }

  @override
  Future<RegenerateTokenOutput> regenerateToken(
    RegenerateTokenInput input,
  ) async {
    regenerateCalls++;
    final gate = regenerateGate;
    if (gate != null) await gate.future;
    return regenerateOutput;
  }
}

final class _FakeAddressSource implements ILocalAddressSource {
  const _FakeAddressSource([this.address = '10.42.0.1']);

  final String? address;

  @override
  Future<String?> primaryAddress() async => address;
}

RemoteAccessCubit _buildCubit(_FakeRuntime runtime, _FakeService service) {
  final cubit = RemoteAccessCubit(
    runtime: runtime,
    service: service,
    addressSource: const _FakeAddressSource(),
  );
  addTearDown(cubit.close);
  return cubit;
}

Widget _section(RemoteAccessCubit cubit) =>
    wrap(SingleChildScrollView(child: RemoteAccessSection(cubit: cubit)));

Future<void> _pumpExpanded(WidgetTester tester, RemoteAccessCubit cubit) async {
  await tester.pumpWidget(_section(cubit));
  await tester.pumpAndSettle();
  await tester.tap(find.text('API por WiFi').first);
  await tester.pumpAndSettle();
}

DdSwitch _switch(WidgetTester tester, Key key) =>
    tester.widget<DdSwitch>(find.byKey(key));

void main() {
  testWidgets('shows progress while the first status is in flight', (
    tester,
  ) async {
    setViewport(tester, const Size(480, 320));
    final gate = Completer<void>();
    final runtime = _FakeRuntime()
      ..statusOutput = const RemoteApiStatusSuccess(_runningHttp)
      ..statusGate = gate;
    final cubit = _buildCubit(runtime, _FakeService());

    await tester.pumpWidget(_section(cubit));
    await tester.pump();
    await tester.tap(find.text('API por WiFi'));
    await tester.pump();

    expect(find.byType(DdProgress), findsOneWidget);
    expect(find.text('Leyendo estado…'), findsOneWidget);

    gate.complete();
    await tester.pumpAndSettle();

    expect(find.byType(DdProgress), findsNothing);
    expect(find.text('Activa'), findsOneWidget);
  });

  testWidgets('shows the running URL and the masked token', (tester) async {
    setViewport(tester, const Size(480, 320));
    final runtime = _FakeRuntime()
      ..statusOutput = const RemoteApiStatusSuccess(_runningHttp);
    final cubit = _buildCubit(runtime, _FakeService());

    await _pumpExpanded(tester, cubit);

    expect(find.text('Activa'), findsOneWidget);
    expect(find.text('http://10.42.0.1:8766'), findsOneWidget);
    expect(find.text('••••3456'), findsOneWidget);
    expect(find.byType(DdInfoRow), findsNWidgets(2));
    expect(_switch(tester, _enabledKey).value, isTrue);
    expect(_switch(tester, _httpsKey).value, isFalse);
    expect(_switch(tester, _authKey).value, isTrue);
    expect(find.byType(DdAlert), findsNothing);
  });

  testWidgets('advertises the LAN address instead of the field default', (
    tester,
  ) async {
    setViewport(tester, const Size(480, 320));
    final runtime = _FakeRuntime()
      ..statusOutput = const RemoteApiStatusSuccess(_runningHttp);
    final cubit = RemoteAccessCubit(
      runtime: runtime,
      service: _FakeService(),
      addressSource: const _FakeAddressSource('192.168.1.50'),
    );
    addTearDown(cubit.close);

    await _pumpExpanded(tester, cubit);

    expect(find.text('http://192.168.1.50:8766'), findsOneWidget);
    expect(find.text('http://10.42.0.1:8766'), findsNothing);
  });

  testWidgets('shows the persisted HTTPS port while stopped', (tester) async {
    setViewport(tester, const Size(480, 320));
    const config = RemoteAccessConfig(httpsEnabled: true, token: 'abc');
    final runtime = _FakeRuntime()
      ..statusOutput = const RemoteApiStatusSuccess(
        RemoteApiStatus(config: config),
      );
    final cubit = _buildCubit(runtime, _FakeService());

    await _pumpExpanded(tester, cubit);

    expect(find.text('Detenida'), findsOneWidget);
    expect(find.text('https://10.42.0.1:8767'), findsOneWidget);
    expect(find.text('••••abc'), findsOneWidget);
  });

  testWidgets('toggles enabled, HTTPS and auth through the switches', (
    tester,
  ) async {
    setViewport(tester, const Size(480, 320));
    final runtime = _FakeRuntime();
    final cubit = _buildCubit(runtime, _FakeService());

    await _pumpExpanded(tester, cubit);

    await tester.ensureVisible(find.byKey(_enabledKey));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(_enabledKey));
    await tester.pumpAndSettle();
    expect(runtime.applied.last.enabled, isTrue);

    await tester.ensureVisible(find.byKey(_httpsKey));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(_httpsKey));
    await tester.pumpAndSettle();
    expect(runtime.applied.last.httpsEnabled, isTrue);
    expect(find.text('https://10.42.0.1:8767'), findsOneWidget);

    await tester.ensureVisible(find.byKey(_authKey));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(_authKey));
    await tester.pumpAndSettle();
    expect(runtime.applied.last.authEnabled, isFalse);
    expect(runtime.applied, hasLength(3));
  });

  testWidgets('regenerates the token and shows the new suffix', (tester) async {
    setViewport(tester, const Size(480, 320));
    final runtime = _FakeRuntime()
      ..statusOutput = const RemoteApiStatusSuccess(_runningHttp);
    final service = _FakeService()
      ..regenerateOutput = const RegenerateTokenSuccess(
        RemoteAccessConfig(enabled: true, token: 'new-token-9876'),
      );
    final cubit = _buildCubit(runtime, service);

    await _pumpExpanded(tester, cubit);
    await tester.ensureVisible(find.byKey(_regenerateKey));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(_regenerateKey));
    await tester.pumpAndSettle();

    expect(service.regenerateCalls, 1);
    expect(find.text('••••9876'), findsOneWidget);
    expect(runtime.applyCalls, 1);
  });

  testWidgets('disables the regenerate button while busy', (tester) async {
    setViewport(tester, const Size(480, 320));
    final gate = Completer<void>();
    final service = _FakeService()
      ..regenerateGate = gate
      ..regenerateOutput = const RegenerateTokenSuccess(
        RemoteAccessConfig(token: 'new-token-1234'),
      );
    final cubit = _buildCubit(_FakeRuntime(), service);

    await _pumpExpanded(tester, cubit);
    await tester.ensureVisible(find.byKey(_regenerateKey));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(_regenerateKey));
    await tester.pump();

    expect(
      tester.widget<DdButton>(find.byKey(_regenerateKey)).onPressed,
      isNull,
    );
    expect(find.text('Aplicando…'), findsOneWidget);

    gate.complete();
    await tester.pumpAndSettle();

    expect(
      tester.widget<DdButton>(find.byKey(_regenerateKey)).onPressed,
      isNotNull,
    );
  });

  testWidgets('shows the apply error and retries with the same config', (
    tester,
  ) async {
    setViewport(tester, const Size(480, 320));
    final runtime = _FakeRuntime()
      ..applyOutput = const RemoteApiStatusFailed(
        CouldNotExecute('control_bind_failed'),
      );
    final cubit = _buildCubit(runtime, _FakeService());

    await _pumpExpanded(tester, cubit);
    await tester.tap(find.byKey(_enabledKey));
    await tester.pumpAndSettle();

    expect(find.byType(DdAlert), findsOneWidget);
    expect(find.text('control_bind_failed'), findsOneWidget);

    runtime.applyOutput = const RemoteApiStatusSuccess(_runningHttp);
    final retry = find.text('Reintentar');
    await tester.ensureVisible(retry);
    await tester.pumpAndSettle();
    await tester.tap(retry);
    await tester.pumpAndSettle();

    expect(runtime.applyCalls, 2);
    expect(find.byType(DdAlert), findsNothing);
    expect(find.text('Activa'), findsOneWidget);
  });

  testWidgets('fits the full section on the 480x320 kiosk', (tester) async {
    setViewport(tester, const Size(480, 320));
    final runtime = _FakeRuntime()
      ..statusOutput = const RemoteApiStatusSuccess(_runningHttp);
    final cubit = _buildCubit(runtime, _FakeService());

    await _pumpExpanded(tester, cubit);
    await tester.ensureVisible(find.byKey(_regenerateKey));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
  });

  testWidgets('encodes the pairing QR with the stored token', (tester) async {
    setViewport(tester, const Size(480, 320));
    final runtime = _FakeRuntime()
      ..statusOutput = const RemoteApiStatusSuccess(_runningHttp);
    final cubit = _buildCubit(runtime, _FakeService());

    await _pumpExpanded(tester, cubit);

    final qr = tester.widget<DdQrCode>(
      find.byKey(const ValueKey<String>('remote-access-pairing-qr')),
    );
    expect(
      qr.data,
      'drydevil://pair?v=1&host=10.42.0.1&port=8766&tls=0'
      '&token=abcdef123456',
    );
  });

  testWidgets('omits the token when none is stored', (tester) async {
    setViewport(tester, const Size(480, 320));
    const config = RemoteAccessConfig(
      enabled: true,
      httpsEnabled: true,
      token: '',
      httpsPort: 8767,
    );
    final runtime = _FakeRuntime()
      ..statusOutput = const RemoteApiStatusSuccess(
        RemoteApiStatus(
          running: true,
          port: 8767,
          scheme: 'https',
          config: config,
        ),
      );
    final cubit = _buildCubit(runtime, _FakeService());

    await _pumpExpanded(tester, cubit);

    final qr = tester.widget<DdQrCode>(
      find.byKey(const ValueKey<String>('remote-access-pairing-qr')),
    );
    expect(qr.data, 'drydevil://pair?v=1&host=10.42.0.1&port=8767&tls=1');
  });

  testWidgets('percent-encodes special characters in the token', (
    tester,
  ) async {
    setViewport(tester, const Size(480, 320));
    const config = RemoteAccessConfig(enabled: true, token: 'a+b/c=');
    final runtime = _FakeRuntime()
      ..statusOutput = const RemoteApiStatusSuccess(
        RemoteApiStatus(
          running: true,
          port: 8766,
          scheme: 'http',
          config: config,
        ),
      );
    final cubit = _buildCubit(runtime, _FakeService());

    await _pumpExpanded(tester, cubit);

    final qr = tester.widget<DdQrCode>(
      find.byKey(const ValueKey<String>('remote-access-pairing-qr')),
    );
    expect(
      qr.data,
      'drydevil://pair?v=1&host=10.42.0.1&port=8766&tls=0'
      '&token=a%2Bb%2Fc%3D',
    );
  });

  testWidgets('resolves an owned cubit from the locator and closes it', (
    tester,
  ) async {
    setViewport(tester, const Size(480, 320));
    final injector = Injector();
    IoCManager.registerDependencies(injector: injector);
    addTearDown(IoCManager.reset);

    final runtime = _FakeRuntime()
      ..statusOutput = const RemoteApiStatusSuccess(_runningHttp);
    final service = _FakeService();
    injector.registerSingleton<IRemoteAccessRuntime>(runtime);
    injector.registerSingleton<IRemoteAccessService>(service);
    late RemoteAccessCubit captured;
    injector.registerFactory<RemoteAccessCubit>(() {
      captured = RemoteAccessCubit(
        runtime: runtime,
        service: service,
        addressSource: const _FakeAddressSource(),
      );
      return captured;
    });

    await tester.pumpWidget(
      wrap(const SingleChildScrollView(child: RemoteAccessSection())),
    );
    await tester.pumpAndSettle();

    expect(find.text('API por WiFi'), findsOneWidget);
    expect(captured.isClosed, isFalse);

    await tester.pumpWidget(const SizedBox.shrink());

    expect(captured.isClosed, isTrue);
    expect(tester.takeException(), isNull);
  });
}
