import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/widgets/dd_alert.dart';
import 'package:dry_devil/core/widgets/dd_progress.dart';
import 'package:dry_devil/core/widgets/dd_switch.dart';
import 'package:dry_devil/infrastructure/ioc_manager.dart';
import 'package:dry_devil/integrations/injector/injector.dart';
import 'package:dry_devil/modules/remote_control/components/remote_control_section/cubit/remote_control_cubit.dart';
import 'package:dry_devil/modules/remote_control/components/remote_control_section/remote_control_section.dart';
import 'package:dry_devil/modules/remote_control/entities/bt_shell_status.dart';
import 'package:dry_devil/modules/remote_control/services/bt_shell/i_bt_shell_service.dart';
import 'package:dry_devil/modules/remote_control/services/bt_shell/input_output/read_bt_shell_status/read_bt_shell_status_input.dart';
import 'package:dry_devil/modules/remote_control/services/bt_shell/input_output/read_bt_shell_status/read_bt_shell_status_output.dart';
import 'package:dry_devil/modules/remote_control/services/bt_shell/input_output/set_bt_shell_enabled/set_bt_shell_enabled_input.dart';
import 'package:dry_devil/modules/remote_control/services/bt_shell/input_output/set_bt_shell_enabled/set_bt_shell_enabled_output.dart';

import '../../../../test_helpers.dart';

const BtShellStatus _installedOff = BtShellStatus(
  isInstalled: true,
  isEnabled: true,
  isActive: false,
);

const BtShellStatus _installedOn = BtShellStatus(
  isInstalled: true,
  isEnabled: true,
  isActive: true,
);

const BtShellStatus _notInstalled = BtShellStatus(
  isInstalled: false,
  isEnabled: false,
  isActive: false,
);

const Key _toggleKey = ValueKey<String>('remote-control-toggle');

const String _notInstalledMessage =
    'El servicio dry-devil-btshell.service no está instalado en esta '
    'Raspberry.';

final class _FakeBtShellService implements IBtShellService {
  ReadBtShellStatusOutput readOutput = const ReadBtShellStatusSuccess(
    _installedOff,
  );

  /// Output returned by the next read triggered after a successful toggle.
  ReadBtShellStatusOutput? readAfterToggle;

  SetBtShellEnabledOutput setOutput = const SetBtShellEnabledSuccess();

  Completer<void>? readGate;
  Completer<void>? setGate;
  int readCalls = 0;
  final List<bool> setCalls = <bool>[];

  @override
  Future<ReadBtShellStatusOutput> readStatus(
    ReadBtShellStatusInput input,
  ) async {
    readCalls++;
    final gate = readGate;
    if (gate != null) await gate.future;
    return readOutput;
  }

  @override
  Future<SetBtShellEnabledOutput> setEnabled(
    SetBtShellEnabledInput input,
  ) async {
    setCalls.add(input.enabled);
    final gate = setGate;
    if (gate != null) await gate.future;
    final next = readAfterToggle;
    if (next != null) {
      readOutput = next;
      readAfterToggle = null;
    }
    return setOutput;
  }
}

RemoteControlCubit _buildCubit(_FakeBtShellService service) {
  final cubit = RemoteControlCubit(service: service);
  addTearDown(cubit.close);
  return cubit;
}

Future<void> _pump(WidgetTester tester, RemoteControlCubit cubit) async {
  await tester.pumpWidget(wrap(RemoteControlSection(cubit: cubit)));
  await tester.pumpAndSettle();
}

DdSwitch _toggle(WidgetTester tester) =>
    tester.widget<DdSwitch>(find.byKey(_toggleKey));

void main() {
  testWidgets('shows an installed inactive unit with the switch off', (
    tester,
  ) async {
    setViewport(tester, const Size(480, 320));
    final service = _FakeBtShellService();
    final cubit = _buildCubit(service);

    await _pump(tester, cubit);

    expect(service.readCalls, 1);
    expect(find.text('Terminal por Bluetooth'), findsOneWidget);
    expect(find.text('Inactiva'), findsOneWidget);
    expect(_toggle(tester).value, isFalse);
    expect(_toggle(tester).onChanged, isNotNull);
    expect(find.byType(DdAlert), findsNothing);
    expect(find.byType(DdProgress), findsNothing);
  });

  testWidgets('shows an installed active unit with the switch on', (
    tester,
  ) async {
    setViewport(tester, const Size(480, 320));
    final service = _FakeBtShellService()
      ..readOutput = const ReadBtShellStatusSuccess(_installedOn);
    final cubit = _buildCubit(service);

    await _pump(tester, cubit);

    expect(find.text('Activa'), findsOneWidget);
    expect(_toggle(tester).value, isTrue);
    expect(_toggle(tester).onChanged, isNotNull);
    expect(find.byType(DdAlert), findsNothing);
  });

  testWidgets('warns when the unit is not installed and disables the switch', (
    tester,
  ) async {
    setViewport(tester, const Size(480, 320));
    final service = _FakeBtShellService()
      ..readOutput = const ReadBtShellStatusSuccess(_notInstalled);
    final cubit = _buildCubit(service);

    await _pump(tester, cubit);

    expect(find.byType(DdAlert), findsOneWidget);
    expect(find.text(_notInstalledMessage), findsOneWidget);
    expect(_toggle(tester).onChanged, isNull);

    await tester.tap(find.byKey(_toggleKey));
    await tester.pumpAndSettle();

    expect(service.setCalls, isEmpty);
  });

  testWidgets('shows the read error and retries from the alert', (
    tester,
  ) async {
    setViewport(tester, const Size(480, 320));
    final service = _FakeBtShellService()
      ..readOutput = const ReadBtShellStatusFailed(
        CouldNotExecute('bt_shell_status_failed'),
      );
    final cubit = _buildCubit(service);

    await _pump(tester, cubit);

    expect(find.byType(DdAlert), findsOneWidget);
    expect(find.text('bt_shell_status_failed'), findsOneWidget);
    expect(_toggle(tester).onChanged, isNull);

    service.readOutput = const ReadBtShellStatusSuccess(_installedOff);
    await tester.tap(find.text('Reintentar'));
    await tester.pumpAndSettle();

    expect(service.readCalls, 2);
    expect(find.byType(DdAlert), findsNothing);
    expect(find.text('Inactiva'), findsOneWidget);
  });

  testWidgets('tapping the switch enables the unit', (tester) async {
    setViewport(tester, const Size(480, 320));
    final service = _FakeBtShellService()
      ..readAfterToggle = const ReadBtShellStatusSuccess(_installedOn);
    final cubit = _buildCubit(service);

    await _pump(tester, cubit);
    await tester.tap(find.byKey(_toggleKey));
    await tester.pumpAndSettle();

    expect(service.setCalls, [true]);
    expect(cubit.state.isOn, isTrue);
    expect(_toggle(tester).value, isTrue);
    expect(find.text('Activa'), findsOneWidget);
  });

  testWidgets('tapping the switch disables the unit', (tester) async {
    setViewport(tester, const Size(480, 320));
    final service = _FakeBtShellService()
      ..readOutput = const ReadBtShellStatusSuccess(_installedOn)
      ..readAfterToggle = const ReadBtShellStatusSuccess(_installedOff);
    final cubit = _buildCubit(service);

    await _pump(tester, cubit);
    await tester.tap(find.byKey(_toggleKey));
    await tester.pumpAndSettle();

    expect(service.setCalls, [false]);
    expect(cubit.state.isOn, isFalse);
    expect(_toggle(tester).value, isFalse);
    expect(find.text('Inactiva'), findsOneWidget);
  });

  testWidgets('disables the switch while a toggle is in flight', (
    tester,
  ) async {
    setViewport(tester, const Size(480, 320));
    final setGate = Completer<void>();
    final service = _FakeBtShellService()
      ..setGate = setGate
      ..readAfterToggle = const ReadBtShellStatusSuccess(_installedOn);
    final cubit = _buildCubit(service);

    await _pump(tester, cubit);
    await tester.tap(find.byKey(_toggleKey));
    await tester.pump();

    expect(service.setCalls, [true]);
    expect(find.text('Cambiando…'), findsOneWidget);
    expect(_toggle(tester).onChanged, isNull);

    await tester.tap(find.byKey(_toggleKey));
    await tester.pump();
    expect(service.setCalls, [true]);

    setGate.complete();
    await tester.pumpAndSettle();

    expect(find.text('Activa'), findsOneWidget);
    expect(_toggle(tester).onChanged, isNotNull);
  });

  testWidgets('shows progress without blocking the first status read', (
    tester,
  ) async {
    setViewport(tester, const Size(480, 320));
    final readGate = Completer<void>();
    final service = _FakeBtShellService()..readGate = readGate;
    final cubit = _buildCubit(service);

    await tester.pumpWidget(wrap(RemoteControlSection(cubit: cubit)));
    await tester.pump();

    expect(find.byType(DdProgress), findsOneWidget);
    expect(find.text('Leyendo estado…'), findsOneWidget);
    expect(_toggle(tester).onChanged, isNull);

    readGate.complete();
    await tester.pumpAndSettle();

    expect(find.byType(DdProgress), findsNothing);
    expect(find.text('Inactiva'), findsOneWidget);
    expect(_toggle(tester).onChanged, isNotNull);
  });

  testWidgets('resolves an owned cubit from the locator and closes it', (
    tester,
  ) async {
    setViewport(tester, const Size(480, 320));
    final injector = Injector();
    IoCManager.registerDependencies(injector: injector);
    addTearDown(IoCManager.reset);
    injector.registerSingleton<IBtShellService>(_FakeBtShellService());

    await tester.pumpWidget(wrap(const RemoteControlSection()));
    await tester.pumpAndSettle();

    expect(find.text('Inactiva'), findsOneWidget);
    expect(_toggle(tester).onChanged, isNotNull);

    await tester.pumpWidget(const SizedBox.shrink());
    expect(tester.takeException(), isNull);
  });
}
