import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/widgets/dd_alert.dart';
import 'package:dry_devil/core/widgets/dd_button.dart';
import 'package:dry_devil/core/widgets/dd_qr_code.dart';
import 'package:dry_devil/core/widgets/dd_switch.dart';
import 'package:dry_devil/infrastructure/ioc_manager.dart';
import 'package:dry_devil/integrations/injector/injector.dart';
import 'package:dry_devil/modules/wifi_hotspot/components/hotspot_panel/cubit/hotspot_cubit.dart';
import 'package:dry_devil/modules/wifi_hotspot/components/hotspot_panel/hotspot_panel.dart';
import 'package:dry_devil/modules/wifi_hotspot/entities/hotspot_config.dart';
import 'package:dry_devil/modules/wifi_hotspot/entities/hotspot_status.dart';
import 'package:dry_devil/modules/wifi_hotspot/services/hotspot/i_hotspot_service.dart';
import 'package:dry_devil/modules/wifi_hotspot/services/hotspot/input_output/read_status/read_hotspot_status_input.dart';
import 'package:dry_devil/modules/wifi_hotspot/services/hotspot/input_output/read_status/read_hotspot_status_output.dart';
import 'package:dry_devil/modules/wifi_hotspot/services/hotspot/input_output/regenerate_credentials/regenerate_credentials_input.dart';
import 'package:dry_devil/modules/wifi_hotspot/services/hotspot/input_output/regenerate_credentials/regenerate_credentials_output.dart';
import 'package:dry_devil/modules/wifi_hotspot/services/hotspot/input_output/set_enabled/set_hotspot_enabled_input.dart';
import 'package:dry_devil/modules/wifi_hotspot/services/hotspot/input_output/set_enabled/set_hotspot_enabled_output.dart';
import 'package:dry_devil/modules/wifi_hotspot/services/hotspot/input_output/set_hidden/set_hotspot_hidden_input.dart';
import 'package:dry_devil/modules/wifi_hotspot/services/hotspot/input_output/set_hidden/set_hotspot_hidden_output.dart';

import '../../../../test_helpers.dart';

const HotspotConfig _config = HotspotConfig(
  ssid: 'dry-devil',
  password: 'password123',
  hidden: false,
  enabled: true,
);
const HotspotConfig _hiddenConfig = HotspotConfig(
  ssid: 'dry-devil',
  password: 'password123',
  hidden: true,
  enabled: true,
);
const HotspotConfig _regeneratedConfig = HotspotConfig(
  ssid: 'dry-devil-new',
  password: 'new-password-456',
  hidden: false,
  enabled: true,
);
const HotspotStatus _running = HotspotStatus(
  running: true,
  config: _config,
  hasSsh: true,
);
const HotspotStatus _stopped = HotspotStatus(running: false, config: _config);
const HotspotStatus _runningWithoutSsh = HotspotStatus(
  running: true,
  config: _config,
);

final class _FakeHotspotService implements IHotspotService {
  ReadHotspotStatusOutput readOutput = const ReadHotspotStatusSuccess(_running);
  SetHotspotEnabledOutput setEnabledOutput = const SetHotspotEnabledSuccess(
    _stopped,
  );
  SetHotspotHiddenOutput setHiddenOutput = const SetHotspotHiddenSuccess(
    _hiddenConfig,
  );
  RegenerateCredentialsOutput regenerateOutput =
      const RegenerateCredentialsSuccess(_regeneratedConfig);

  final List<bool> enabledValues = <bool>[];
  final List<bool> hiddenValues = <bool>[];
  int readCalls = 0;
  int regenerateCalls = 0;
  Completer<void>? readGate;
  Completer<void>? enabledGate;

  @override
  Future<ReadHotspotStatusOutput> readStatus(
    ReadHotspotStatusInput input,
  ) async {
    readCalls++;
    final gate = readGate;
    if (gate != null) await gate.future;
    return readOutput;
  }

  @override
  Future<SetHotspotEnabledOutput> setEnabled(
    SetHotspotEnabledInput input,
  ) async {
    enabledValues.add(input.enabled);
    final gate = enabledGate;
    if (gate != null) await gate.future;
    return setEnabledOutput;
  }

  @override
  Future<SetHotspotHiddenOutput> setHidden(SetHotspotHiddenInput input) async {
    hiddenValues.add(input.hidden);
    return setHiddenOutput;
  }

  @override
  Future<RegenerateCredentialsOutput> regenerateCredentials(
    RegenerateCredentialsInput input,
  ) async {
    regenerateCalls++;
    return regenerateOutput;
  }
}

HotspotCubit _buildCubit(_FakeHotspotService service) {
  final cubit = HotspotCubit(service: service);
  addTearDown(cubit.close);
  return cubit;
}

Future<void> _pumpPanel(WidgetTester tester, HotspotCubit cubit) async {
  await tester.pumpWidget(wrap(HotspotPanel(cubit: cubit)));
  await tester.pumpAndSettle();
}

DdSwitch _switch(WidgetTester tester, String key) =>
    tester.widget<DdSwitch>(find.byKey(ValueKey<String>(key)));

Future<void> _ensureVisible(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('shows progress while the first status is in flight', (
    tester,
  ) async {
    setViewport(tester, const Size(480, 320));
    final gate = Completer<void>();
    final service = _FakeHotspotService()..readGate = gate;
    final cubit = _buildCubit(service);

    await tester.pumpWidget(wrap(HotspotPanel(cubit: cubit)));
    await tester.pump();

    expect(find.text('Leyendo estado…'), findsOneWidget);

    gate.complete();
    await tester.pumpAndSettle();

    expect(find.text('Leyendo estado…'), findsNothing);
    expect(find.text('Activa'), findsOneWidget);
  });

  testWidgets('shows the busy status while a toggle is in flight', (
    tester,
  ) async {
    setViewport(tester, const Size(480, 320));
    final gate = Completer<void>();
    final service = _FakeHotspotService()..enabledGate = gate;
    final cubit = _buildCubit(service);

    await _pumpPanel(tester, cubit);
    await tester.tap(find.byKey(const ValueKey<String>('hotspot-enabled')));
    await tester.pump();

    expect(find.text('Aplicando…'), findsOneWidget);

    gate.complete();
    await tester.pumpAndSettle();
    expect(find.text('Aplicando…'), findsNothing);
  });

  testWidgets('shows placeholders when the hotspot has no credentials', (
    tester,
  ) async {
    setViewport(tester, const Size(480, 320));
    final cubit = _buildCubit(
      _FakeHotspotService()
        ..readOutput = const ReadHotspotStatusSuccess(
          HotspotStatus(running: false, config: HotspotConfig()),
        ),
    );

    await _pumpPanel(tester, cubit);

    expect(find.text('Sin configurar'), findsNWidgets(2));
    expect(find.byKey(const ValueKey<String>('hotspot-qr')), findsOneWidget);
  });

  testWidgets('blocks activation until credentials are regenerated', (
    tester,
  ) async {
    setViewport(tester, const Size(480, 320));
    final service = _FakeHotspotService()
      ..readOutput = const ReadHotspotStatusSuccess(
        HotspotStatus(running: false, config: HotspotConfig()),
      );
    final cubit = _buildCubit(service);

    await _pumpPanel(tester, cubit);

    expect(_switch(tester, 'hotspot-enabled').onChanged, isNull);
    expect(_switch(tester, 'hotspot-hidden').onChanged, isNotNull);
    expect(find.textContaining('Generá credenciales'), findsOneWidget);

    final regenerate = find.byKey(const ValueKey<String>('hotspot-regenerate'));
    expect(tester.widget<DdButton>(regenerate).onPressed, isNotNull);

    await _ensureVisible(tester, regenerate);
    await tester.tap(regenerate);
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey<String>('hotspot-regenerate-confirm')),
    );
    await tester.pumpAndSettle();

    expect(service.regenerateCalls, 1);
    expect(find.textContaining('Generá credenciales'), findsNothing);
    expect(_switch(tester, 'hotspot-enabled').onChanged, isNotNull);
  });

  testWidgets('enables activation when credentials already exist', (
    tester,
  ) async {
    setViewport(tester, const Size(480, 320));
    final cubit = _buildCubit(
      _FakeHotspotService()
        ..readOutput = const ReadHotspotStatusSuccess(
          HotspotStatus(running: false, config: _config, hasSsh: true),
        ),
    );

    await _pumpPanel(tester, cubit);

    expect(_switch(tester, 'hotspot-enabled').onChanged, isNotNull);
    expect(find.textContaining('Generá credenciales'), findsNothing);
  });

  testWidgets('shows a stopped hotspot with its credentials and QR', (
    tester,
  ) async {
    setViewport(tester, const Size(480, 320));
    final cubit = _buildCubit(
      _FakeHotspotService()
        ..readOutput = const ReadHotspotStatusSuccess(
          HotspotStatus(running: false, config: _config, hasSsh: true),
        ),
    );

    await _pumpPanel(tester, cubit);

    expect(find.text('Detenida'), findsOneWidget);
    expect(_switch(tester, 'hotspot-enabled').value, isFalse);
    expect(_switch(tester, 'hotspot-hidden').value, isFalse);
    expect(find.text('••••••••'), findsOneWidget);
    expect(find.text('ssh pi@10.42.0.1'), findsOneWidget);

    final qr = tester.widget<DdQrCode>(
      find.byKey(const ValueKey<String>('hotspot-qr')),
    );
    expect(qr.data, _config.wifiQrPayload);
    expect(find.text('Escanea para unirte a la red'), findsOneWidget);
    expect(find.byType(DdAlert), findsNothing);
  });

  testWidgets('shows the active status and warns when SSH is inactive', (
    tester,
  ) async {
    setViewport(tester, const Size(480, 320));
    final cubit = _buildCubit(
      _FakeHotspotService()
        ..readOutput = const ReadHotspotStatusSuccess(_runningWithoutSsh),
    );

    await _pumpPanel(tester, cubit);

    expect(find.text('Activa'), findsOneWidget);
    expect(_switch(tester, 'hotspot-enabled').value, isTrue);
    expect(find.textContaining('SSH no está activo'), findsOneWidget);
  });

  testWidgets('toggles the hotspot and the hidden flag', (tester) async {
    setViewport(tester, const Size(480, 320));
    final service = _FakeHotspotService()
      ..readOutput = const ReadHotspotStatusSuccess(_stopped);
    final cubit = _buildCubit(service);

    await _pumpPanel(tester, cubit);

    await tester.tap(find.byKey(const ValueKey<String>('hotspot-enabled')));
    await tester.pumpAndSettle();
    expect(service.enabledValues, [true]);

    await tester.tap(find.byKey(const ValueKey<String>('hotspot-hidden')));
    await tester.pumpAndSettle();
    expect(service.hiddenValues, [true]);
    expect(_switch(tester, 'hotspot-hidden').value, isTrue);
  });

  testWidgets('reveals and hides the password without a keyboard', (
    tester,
  ) async {
    setViewport(tester, const Size(480, 320));
    final cubit = _buildCubit(_FakeHotspotService());

    await _pumpPanel(tester, cubit);
    await _ensureVisible(
      tester,
      find.byKey(const ValueKey<String>('hotspot-show-password')),
    );

    await tester.tap(
      find.byKey(const ValueKey<String>('hotspot-show-password')),
    );
    await tester.pumpAndSettle();

    expect(find.text('password123'), findsOneWidget);
    expect(find.text('••••••••'), findsNothing);

    await tester.tap(
      find.byKey(const ValueKey<String>('hotspot-show-password')),
    );
    await tester.pumpAndSettle();
    expect(find.text('password123'), findsNothing);
  });

  testWidgets('regenerates only after the confirmation dialog', (tester) async {
    setViewport(tester, const Size(480, 320));
    final service = _FakeHotspotService();
    final cubit = _buildCubit(service);

    await _pumpPanel(tester, cubit);
    final regenerate = find.byKey(const ValueKey<String>('hotspot-regenerate'));
    await _ensureVisible(tester, regenerate);
    await tester.tap(regenerate);
    await tester.pumpAndSettle();

    await tester.tap(
      find.byKey(const ValueKey<String>('hotspot-regenerate-cancel')),
    );
    await tester.pumpAndSettle();
    expect(service.regenerateCalls, 0);
    expect(cubit.state.status?.config.ssid, 'dry-devil');

    await _ensureVisible(tester, regenerate);
    await tester.tap(regenerate);
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey<String>('hotspot-regenerate-confirm')),
    );
    await tester.pumpAndSettle();

    expect(service.regenerateCalls, 1);
    expect(cubit.state.status?.config.ssid, 'dry-devil-new');
    expect(find.text('dry-devil-new'), findsOneWidget);
  });

  testWidgets('shows an error and retries the status read', (tester) async {
    setViewport(tester, const Size(480, 320));
    final service = _FakeHotspotService()
      ..readOutput = const ReadHotspotStatusFailed(
        CouldNotExecute('read_failed'),
      );
    final cubit = _buildCubit(service);

    await _pumpPanel(tester, cubit);

    expect(find.byType(DdAlert), findsOneWidget);
    expect(find.text('read_failed'), findsOneWidget);

    service.readOutput = const ReadHotspotStatusSuccess(_running);
    final retry = find.text('Reintentar');
    await _ensureVisible(tester, retry);
    await tester.tap(retry);
    await tester.pumpAndSettle();

    expect(service.readCalls, 2);
    expect(find.byType(DdAlert), findsNothing);
    expect(find.text('Activa'), findsOneWidget);
  });

  testWidgets('opens and closes the enlarged QR dialog', (tester) async {
    setViewport(tester, const Size(480, 320));
    final cubit = _buildCubit(_FakeHotspotService());

    await _pumpPanel(tester, cubit);
    final expand = find.byKey(const ValueKey<String>('hotspot-qr-expand'));
    await _ensureVisible(tester, expand);
    await tester.tap(expand);
    await tester.pumpAndSettle();

    final large = tester.widget<DdQrCode>(
      find.byKey(const ValueKey<String>('hotspot-qr-large')),
    );
    expect(large.size, 280);
    expect(large.data, _config.wifiQrPayload);

    final close = find.text('Cerrar');
    await _ensureVisible(tester, close);
    await tester.tap(close);
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey<String>('hotspot-qr-large')),
      findsNothing,
    );
  });

  testWidgets('fits the full panel on the 480x320 kiosk', (tester) async {
    setViewport(tester, const Size(480, 320));
    final cubit = _buildCubit(_FakeHotspotService());

    await _pumpPanel(tester, cubit);
    await _ensureVisible(
      tester,
      find.byKey(const ValueKey<String>('hotspot-regenerate')),
    );

    expect(tester.takeException(), isNull);
  });

  testWidgets('does not close an injected cubit', (tester) async {
    final cubit = _buildCubit(_FakeHotspotService());

    await _pumpPanel(tester, cubit);
    await tester.pumpWidget(const SizedBox.shrink());

    expect(cubit.isClosed, isFalse);
  });

  testWidgets('resolves an owned cubit from the locator and closes it', (
    tester,
  ) async {
    setViewport(tester, const Size(480, 320));
    final injector = Injector();
    IoCManager.registerDependencies(injector: injector);
    addTearDown(IoCManager.reset);
    final service = _FakeHotspotService();
    injector.registerSingleton<IHotspotService>(service);
    late HotspotCubit captured;
    injector.registerFactory<HotspotCubit>(() {
      captured = HotspotCubit(service: service);
      return captured;
    });

    await tester.pumpWidget(wrap(const HotspotPanel()));
    await tester.pumpAndSettle();

    expect(find.text('Activa'), findsOneWidget);
    expect(captured.isClosed, isFalse);

    await tester.pumpWidget(const SizedBox.shrink());

    expect(captured.isClosed, isTrue);
    expect(tester.takeException(), isNull);
  });
}
