import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/widgets/dd_alert.dart';
import 'package:dry_devil/core/widgets/dd_progress.dart';
import 'package:dry_devil/core/widgets/dd_scroll_area.dart';
import 'package:dry_devil/core/widgets/dd_switch.dart';
import 'package:dry_devil/infrastructure/ioc_manager.dart';
import 'package:dry_devil/integrations/injector/injector.dart';
import 'package:dry_devil/modules/field_control/components/field_control_section/cubit/field_control_cubit.dart';
import 'package:dry_devil/modules/field_control/components/field_control_section/field_control_section.dart';
import 'package:dry_devil/modules/field_control/entities/field_service.dart';
import 'package:dry_devil/modules/field_control/services/field_control/i_field_control_service.dart';
import 'package:dry_devil/modules/field_control/services/field_control/input_output/read_status/read_field_status_output.dart';

import '../../../../test_helpers.dart';
import '../../field_control_test_helpers.dart';

const Key _prepareKey = ValueKey<String>('field-control-prepare');
const Key _pairingKey = ValueKey<String>('field-control-pairing');
const Key _bluetoothKey = ValueKey<String>('field-control-bluetooth');
const Key _terminalKey = ValueKey<String>('field-control-terminal');
const Key _controlKey = ValueKey<String>('field-control-control');
const Key _kioskKey = ValueKey<String>('field-control-kiosk');
const Key _displayKey = ValueKey<String>('field-control-display');
const Key _poweroffKey = ValueKey<String>('field-control-poweroff');
const Key _rebootKey = ValueKey<String>('field-control-reboot');
const Key _poweroffCancelKey = ValueKey<String>(
  'field-control-poweroff-cancel',
);
const Key _poweroffConfirmKey = ValueKey<String>(
  'field-control-poweroff-confirm',
);
const Key _rebootCancelKey = ValueKey<String>('field-control-reboot-cancel');
const Key _rebootConfirmKey = ValueKey<String>('field-control-reboot-confirm');

const String _notInstalledMessage =
    'Los scripts de campo no están instalados. Actualizá el paquete .deb.';

ReadFieldStatusOutput _status(
  FieldService service, {
  bool installed = true,
  bool enabled = false,
  bool active = false,
  int remainingSeconds = 0,
}) {
  return ReadFieldStatusSuccess(
    fieldStatus(
      service,
      installed: installed,
      enabled: enabled,
      active: active,
      remainingSeconds: remainingSeconds,
    ),
  );
}

void _seedAll(
  FakeFieldControlService service, {
  bool installed = true,
  bool active = false,
}) {
  for (final fieldService in FieldService.values) {
    if (fieldService == FieldService.poweroff ||
        fieldService == FieldService.field) {
      continue;
    }
    service.readOutputs[fieldService] = _status(
      fieldService,
      installed: installed,
      enabled: active,
      active: active,
    );
  }
}

FieldControlCubit _buildCubit(FakeFieldControlService service) {
  final cubit = FieldControlCubit(service: service);
  addTearDown(cubit.close);
  return cubit;
}

Future<void> _pump(WidgetTester tester, FieldControlCubit cubit) async {
  await tester.pumpWidget(
    wrap(DdScrollArea(child: FieldControlSection(cubit: cubit))),
  );
  await tester.pumpAndSettle();
}

Future<void> _tapKey(WidgetTester tester, Key key) async {
  final finder = find.byKey(key);
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

DdSwitch _switch(WidgetTester tester, Key key) =>
    tester.widget<DdSwitch>(find.byKey(key));

void main() {
  testWidgets('renders the field panel, switches and actions', (tester) async {
    setViewport(tester, const Size(480, 320));
    final service = FakeFieldControlService()
      ..readOutputs[FieldService.bluetooth] = _status(
        FieldService.bluetooth,
        active: true,
      )
      ..readOutputs[FieldService.terminal] = _status(
        FieldService.terminal,
        active: true,
      )
      ..readOutputs[FieldService.control] = _status(
        FieldService.control,
        active: true,
      )
      ..readOutputs[FieldService.kiosk] = _status(
        FieldService.kiosk,
        enabled: true,
      )
      ..readOutputs[FieldService.pairing] = _status(
        FieldService.pairing,
        active: true,
        remainingSeconds: 42,
      )
      ..readOutputs[FieldService.display] = _status(
        FieldService.display,
        active: true,
      );
    final cubit = _buildCubit(service);

    await _pump(tester, cubit);

    expect(find.text('Funciones de campo'), findsOneWidget);
    expect(find.text('Equipo preparado'), findsOneWidget);
    expect(find.text('Preparar para campo'), findsOneWidget);
    expect(find.text('Bluetooth'), findsOneWidget);
    expect(find.text('Terminal por Bluetooth'), findsOneWidget);
    expect(find.text('Servidor de control'), findsOneWidget);
    expect(find.text('Iniciar con el sistema'), findsOneWidget);
    expect(find.text('Usar pantalla'), findsOneWidget);
    expect(find.text('Modo pareo (120 s)'), findsOneWidget);
    expect(find.text('Pareo:'), findsOneWidget);
    expect(find.text('42s restantes'), findsOneWidget);
    expect(find.byKey(_poweroffKey), findsOneWidget);
    expect(find.byKey(_rebootKey), findsOneWidget);
    expect(_switch(tester, _bluetoothKey).value, isTrue);
    expect(_switch(tester, _terminalKey).value, isTrue);
    expect(_switch(tester, _controlKey).value, isTrue);
    expect(_switch(tester, _kioskKey).value, isTrue);
    expect(_switch(tester, _displayKey).value, isTrue);
    expect(_switch(tester, _bluetoothKey).onChanged, isNotNull);
    expect(find.byType(DdAlert), findsNothing);
  });

  testWidgets('shows Pendiente without the core services active', (
    tester,
  ) async {
    setViewport(tester, const Size(480, 320));
    final service = FakeFieldControlService();
    _seedAll(service);
    final cubit = _buildCubit(service);

    await _pump(tester, cubit);

    expect(find.text('Pendiente'), findsOneWidget);
    expect(find.text('Equipo preparado'), findsNothing);
  });

  testWidgets('disables the switches and warns when scripts are missing', (
    tester,
  ) async {
    setViewport(tester, const Size(480, 320));
    final service = FakeFieldControlService();
    _seedAll(service, installed: false);
    final cubit = _buildCubit(service);

    await _pump(tester, cubit);

    expect(find.byType(DdAlert), findsOneWidget);
    expect(find.text(_notInstalledMessage), findsOneWidget);
    expect(_switch(tester, _bluetoothKey).onChanged, isNull);
    expect(_switch(tester, _displayKey).onChanged, isNull);
    expect(find.byKey(_prepareKey), findsOneWidget);
  });

  testWidgets(
    'toggles Bluetooth, remote control and display through the cubit',
    (tester) async {
      setViewport(tester, const Size(480, 320));
      final service = FakeFieldControlService();
      _seedAll(service);
      final cubit = _buildCubit(service);

      await _pump(tester, cubit);

      await _tapKey(tester, _bluetoothKey);
      expect(service.actionCalls.last.service, FieldService.bluetooth);
      expect(service.actionCalls.last.action, 'on');

      await _tapKey(tester, _terminalKey);
      expect(service.actionCalls.last.service, FieldService.terminal);
      expect(service.actionCalls.last.action, 'on');

      await _tapKey(tester, _kioskKey);
      expect(service.actionCalls.last.service, FieldService.kiosk);
      expect(service.actionCalls.last.action, 'on');

      await _tapKey(tester, _displayKey);
      expect(service.actionCalls.last.service, FieldService.display);
      expect(service.actionCalls.last.action, 'on');

      await _tapKey(tester, _controlKey);
      expect(service.actionCalls.last.service, FieldService.control);
      expect(service.actionCalls.last.action, 'on');
    },
  );

  testWidgets('prepare runs the aggregate action', (tester) async {
    setViewport(tester, const Size(480, 320));
    final service = FakeFieldControlService();
    _seedAll(service);
    final cubit = _buildCubit(service);

    await _pump(tester, cubit);
    await _tapKey(tester, _prepareKey);

    expect(service.prepareCalls, 1);
    expect(cubit.state.prepared, isTrue);
    expect(find.text('Equipo preparado'), findsOneWidget);
  });

  testWidgets('pairing button opens the 120 second window', (tester) async {
    setViewport(tester, const Size(480, 320));
    final service = FakeFieldControlService();
    _seedAll(service);
    final cubit = _buildCubit(service);

    await _pump(tester, cubit);
    await _tapKey(tester, _pairingKey);

    expect(service.actionCalls.single.service, FieldService.pairing);
    expect(service.actionCalls.single.action, 'on');
    expect(service.actionCalls.single.seconds, 120);
  });

  testWidgets('poweroff dialog cancels and confirms', (tester) async {
    setViewport(tester, const Size(480, 320));
    final service = FakeFieldControlService();
    _seedAll(service);
    final cubit = _buildCubit(service);

    await _pump(tester, cubit);

    await _tapKey(tester, _poweroffKey);
    expect(find.byKey(_poweroffCancelKey), findsOneWidget);
    expect(find.byKey(_poweroffConfirmKey), findsOneWidget);

    await _tapKey(tester, _poweroffCancelKey);
    expect(service.actionCalls, isEmpty);

    await _tapKey(tester, _poweroffKey);
    await _tapKey(tester, _poweroffConfirmKey);

    expect(service.actionCalls.single.service, FieldService.poweroff);
    expect(service.actionCalls.single.action, 'poweroff');
    expect(find.byKey(_poweroffConfirmKey), findsNothing);
  });

  testWidgets('reboot dialog cancels and confirms', (tester) async {
    setViewport(tester, const Size(480, 320));
    final service = FakeFieldControlService();
    _seedAll(service);
    final cubit = _buildCubit(service);

    await _pump(tester, cubit);

    await _tapKey(tester, _rebootKey);
    await _tapKey(tester, _rebootCancelKey);
    expect(service.actionCalls, isEmpty);

    await _tapKey(tester, _rebootKey);
    await _tapKey(tester, _rebootConfirmKey);

    expect(service.actionCalls.single.action, 'reboot');
  });

  testWidgets('shows the read error and retries from the alert', (
    tester,
  ) async {
    setViewport(tester, const Size(480, 320));
    final service = FakeFieldControlService()
      ..readOutputs[FieldService.bluetooth] = const ReadFieldStatusFailed(
        CouldNotExecute('bt_status_failed'),
      );
    final cubit = _buildCubit(service);

    await _pump(tester, cubit);

    expect(find.byType(DdAlert), findsOneWidget);
    expect(find.text('bt_status_failed'), findsOneWidget);

    service.readOutputs[FieldService.bluetooth] = _status(
      FieldService.bluetooth,
    );
    final retry = find.text('Reintentar');
    await tester.ensureVisible(retry);
    await tester.pumpAndSettle();
    await tester.tap(retry);
    await tester.pumpAndSettle();

    expect(service.readCalls, hasLength(14));
    expect(find.byType(DdAlert), findsNothing);
    expect(find.text('Pendiente'), findsOneWidget);
  });

  testWidgets('shows progress while the first status is read', (tester) async {
    setViewport(tester, const Size(480, 320));
    final gate = Completer<void>();
    final service = FakeFieldControlService()..readGate = gate;
    final cubit = _buildCubit(service);

    await tester.pumpWidget(
      wrap(DdScrollArea(child: FieldControlSection(cubit: cubit))),
    );
    await tester.pump();

    expect(find.byType(DdProgress), findsOneWidget);
    expect(find.text('Leyendo estado…'), findsOneWidget);

    gate.complete();
    await tester.pumpAndSettle();
    expect(find.byType(DdProgress), findsNothing);
    expect(find.text('Pendiente'), findsOneWidget);
  });

  testWidgets('fits the kiosk without overflowing', (tester) async {
    setViewport(tester, const Size(480, 320));
    final service = FakeFieldControlService();
    _seedAll(service, active: true);
    final cubit = _buildCubit(service);

    await _pump(tester, cubit);
    await tester.ensureVisible(find.byKey(_rebootKey));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
  });

  testWidgets('resolves an owned cubit from the locator and closes it', (
    tester,
  ) async {
    setViewport(tester, const Size(480, 320));
    final injector = Injector();
    IoCManager.registerDependencies(injector: injector);
    addTearDown(IoCManager.reset);
    injector.registerSingleton<IFieldControlService>(FakeFieldControlService());

    await tester.pumpWidget(
      wrap(const DdScrollArea(child: FieldControlSection())),
    );
    await tester.pumpAndSettle();

    expect(find.text('Funciones de campo'), findsOneWidget);
    expect(find.text('Pendiente'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    expect(tester.takeException(), isNull);
  });
}
