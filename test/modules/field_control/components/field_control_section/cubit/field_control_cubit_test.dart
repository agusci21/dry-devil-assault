import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/field_control/components/field_control_section/cubit/field_control_cubit.dart';
import 'package:dry_devil/modules/field_control/components/field_control_section/cubit/field_control_state.dart';
import 'package:dry_devil/modules/field_control/entities/field_service.dart';
import 'package:dry_devil/modules/field_control/services/field_control/input_output/prepare_field/prepare_field_output.dart';
import 'package:dry_devil/modules/field_control/services/field_control/input_output/read_status/read_field_status_output.dart';
import 'package:dry_devil/modules/field_control/services/field_control/input_output/run_action/run_field_action_output.dart';

import '../../../field_control_test_helpers.dart';

const List<FieldService> _statusServices = <FieldService>[
  FieldService.bluetooth,
  FieldService.terminal,
  FieldService.control,
  FieldService.kiosk,
  FieldService.pairing,
  FieldService.display,
  FieldService.dataPort,
];

ReadFieldStatusOutput _installed(
  FieldService service, {
  bool enabled = false,
  bool active = false,
  int remainingSeconds = 0,
}) {
  return ReadFieldStatusSuccess(
    fieldStatus(
      service,
      enabled: enabled,
      active: active,
      remainingSeconds: remainingSeconds,
    ),
  );
}

void main() {
  late FakeFieldControlService service;
  late FieldControlCubit cubit;

  setUp(() {
    service = FakeFieldControlService();
    cubit = FieldControlCubit(service: service);
    addTearDown(cubit.close);
  });

  test('load reads the seven services and keeps the successes', () async {
    for (final fieldService in _statusServices) {
      service.readOutputs[fieldService] = _installed(fieldService);
    }

    await cubit.load();

    expect(service.readCalls, _statusServices);
    expect(cubit.state.statuses, hasLength(7));
    expect(cubit.state.isLoading, isFalse);
    expect(cubit.state.error, isNull);
    expect(cubit.state.isAnyInstalled, isTrue);
  });

  test(
    'load remembers the first failure and keeps the other statuses',
    () async {
      service.readOutputs[FieldService.bluetooth] = _installed(
        FieldService.bluetooth,
      );
      service.readOutputs[FieldService.terminal] = const ReadFieldStatusFailed(
        CouldNotExecute('terminal_status_failed'),
      );
      service.readOutputs[FieldService.control] = const ReadFieldStatusFailed(
        GenericError(),
      );

      await cubit.load();

      expect(cubit.state.statuses, hasLength(5));
      expect(cubit.state.statusOf(FieldService.terminal), isNull);
      expect(cubit.state.statusOf(FieldService.control), isNull);
      expect(cubit.state.statusOf(FieldService.bluetooth), isNotNull);
      expect(cubit.state.error?.code, 'terminal_status_failed');
      expect(cubit.state.isLoading, isFalse);
    },
  );

  test(
    'load normalizes a thrown read to UnexpectedError and continues',
    () async {
      service.throwingReads.add(FieldService.bluetooth);

      await cubit.load();

      expect(cubit.state.statuses, hasLength(6));
      expect(cubit.state.error, isA<UnexpectedError>());
      expect(cubit.state.error!.message, contains('read failed'));
      expect(cubit.state.isLoading, isFalse);
    },
  );

  test('toggle runs on/off and re-reads the service status', () async {
    service.readOutputs[FieldService.bluetooth] = _installed(
      FieldService.bluetooth,
      active: false,
    );
    await cubit.load();
    service.readCalls.clear();
    service.readOutputs[FieldService.bluetooth] = _installed(
      FieldService.bluetooth,
      active: true,
    );

    await cubit.toggle(FieldService.bluetooth, true);

    expect(service.actionCalls, hasLength(1));
    expect(service.actionCalls.single.service, FieldService.bluetooth);
    expect(service.actionCalls.single.action, 'on');
    expect(service.readCalls, _statusServices);
    expect(cubit.state.statusOf(FieldService.bluetooth)!.active, isTrue);
    expect(cubit.state.isBusy, isFalse);
  });

  test('toggle sends off when disabling', () async {
    await cubit.load();
    service.actionCalls.clear();

    await cubit.toggle(FieldService.kiosk, false);

    expect(service.actionCalls.single.service, FieldService.kiosk);
    expect(service.actionCalls.single.action, 'off');
  });

  test('toggle keeps the normalized error on failure', () async {
    service.actionOutput = const RunFieldActionFailed(
      CouldNotExecute('field_action_failed'),
    );

    await cubit.toggle(FieldService.bluetooth, true);

    expect(cubit.state.error?.code, 'field_action_failed');
    expect(cubit.state.isBusy, isFalse);
    expect(service.readCalls, isEmpty);
  });

  test('toggle normalizes a thrown action', () async {
    service.throwOnAction = true;

    await cubit.toggle(FieldService.bluetooth, true);

    expect(cubit.state.error, isA<UnexpectedError>());
    expect(cubit.state.isBusy, isFalse);
  });

  test('startPairing sends the default 120 second window', () async {
    await cubit.startPairing();

    expect(service.actionCalls, hasLength(1));
    expect(service.actionCalls.single.service, FieldService.pairing);
    expect(service.actionCalls.single.action, 'on');
    expect(service.actionCalls.single.seconds, 120);
    expect(service.readCalls, _statusServices);
  });

  test('startPairing surfaces failures and thrown actions', () async {
    service.actionOutput = const RunFieldActionFailed(
      CouldNotExecute('pairing_failed'),
    );

    await cubit.startPairing();

    expect(cubit.state.error?.code, 'pairing_failed');
    expect(cubit.state.isBusy, isFalse);
    expect(service.readCalls, isEmpty);

    service.throwOnAction = true;
    await cubit.startPairing();

    expect(cubit.state.error, isA<UnexpectedError>());
  });

  test('prepare marks the device as prepared and re-reads status', () async {
    await cubit.prepare();

    expect(service.prepareCalls, 1);
    expect(cubit.state.prepared, isTrue);
    expect(cubit.state.isPrepared, isTrue);
    expect(service.readCalls, _statusServices);
    expect(cubit.state.isBusy, isFalse);
  });

  test('prepare keeps the error and does not re-read on failure', () async {
    service.prepareOutput = const PrepareFieldFailed(
      CouldNotExecute('field_prepare_failed'),
    );

    await cubit.prepare();

    expect(cubit.state.error?.code, 'field_prepare_failed');
    expect(cubit.state.prepared, isFalse);
    expect(cubit.state.isBusy, isFalse);
    expect(service.readCalls, isEmpty);
  });

  test('prepare normalizes a thrown action', () async {
    service.throwOnPrepare = true;

    await cubit.prepare();

    expect(cubit.state.error, isA<UnexpectedError>());
    expect(cubit.state.prepared, isFalse);
    expect(cubit.state.isBusy, isFalse);
  });

  test('setDisplay sends on and off', () async {
    await cubit.setDisplay(true);
    await cubit.setDisplay(false);

    expect(service.actionCalls, hasLength(2));
    expect(service.actionCalls.first.service, FieldService.display);
    expect(service.actionCalls.first.action, 'on');
    expect(service.actionCalls.last.action, 'off');
  });

  test('setDisplay surfaces failures and thrown actions', () async {
    service.actionOutput = const RunFieldActionFailed(
      CouldNotExecute('display_failed'),
    );

    await cubit.setDisplay(true);

    expect(cubit.state.error?.code, 'display_failed');
    expect(cubit.state.isBusy, isFalse);

    service.throwOnAction = true;
    await cubit.setDisplay(false);

    expect(cubit.state.error, isA<UnexpectedError>());
  });

  test('power sends poweroff and reboot without re-reading status', () async {
    await cubit.load();
    service.readCalls.clear();

    await cubit.power(FieldPowerAction.poweroff);
    await cubit.power(FieldPowerAction.reboot);

    expect(service.actionCalls, hasLength(2));
    expect(service.actionCalls.first.service, FieldService.poweroff);
    expect(service.actionCalls.first.action, 'poweroff');
    expect(service.actionCalls.last.action, 'reboot');
    expect(service.readCalls, isEmpty);
    expect(cubit.state.isBusy, isFalse);
  });

  test('power surfaces failures and thrown actions', () async {
    service.actionOutput = const RunFieldActionFailed(
      CouldNotExecute('power_failed'),
    );

    await cubit.power(FieldPowerAction.poweroff);

    expect(cubit.state.error?.code, 'power_failed');
    expect(cubit.state.isBusy, isFalse);

    service.throwOnAction = true;
    await cubit.power(FieldPowerAction.reboot);

    expect(cubit.state.error, isA<UnexpectedError>());
  });

  test('ignores toggle while another action is in flight', () async {
    service.actionGate = Completer<void>();
    await cubit.load();

    final first = cubit.toggle(FieldService.bluetooth, true);
    await cubit.toggle(FieldService.bluetooth, false);
    await cubit.startPairing();
    await cubit.prepare();
    await cubit.setDisplay(true);
    await cubit.power(FieldPowerAction.poweroff);

    expect(service.actionCalls, hasLength(1));
    expect(service.prepareCalls, 0);

    service.actionGate!.complete();
    await first;
  });

  test('ignores actions while the status is loading', () async {
    service.readGate = Completer<void>();

    final loading = cubit.load();
    await cubit.load();
    await cubit.toggle(FieldService.bluetooth, true);
    await cubit.startPairing();
    await cubit.prepare();
    await cubit.setDisplay(true);
    await cubit.power(FieldPowerAction.poweroff);

    expect(service.readCalls, <FieldService>[FieldService.bluetooth]);
    expect(service.actionCalls, isEmpty);
    expect(service.prepareCalls, 0);

    service.readGate!.complete();
    await loading;
    expect(service.readCalls, _statusServices);
  });

  test('clearError removes the last error', () async {
    service.readOutputs[FieldService.bluetooth] = const ReadFieldStatusFailed(
      CouldNotExecute('bt_status_failed'),
    );
    await cubit.load();
    expect(cubit.state.error, isNotNull);

    cubit.clearError();

    expect(cubit.state.error, isNull);
  });

  test('state derives readiness and supports sentinel copyWith', () {
    const empty = FieldControlState();
    expect(empty.statusOf(FieldService.bluetooth), isNull);
    expect(empty.isAnyInstalled, isFalse);
    expect(empty.isPrepared, isFalse);

    final ready = empty.copyWith(
      statuses: [
        fieldStatus(FieldService.bluetooth, active: true),
        fieldStatus(FieldService.terminal, active: true),
        fieldStatus(FieldService.control, active: true),
      ],
    );
    expect(ready.isAnyInstalled, isTrue);
    expect(ready.isPrepared, isTrue);
    expect(ready.copyWith(), ready);
    expect(ready.copyWith(error: null).error, isNull);
    expect(ready.copyWith(prepared: true).prepared, isTrue);
  });
}
