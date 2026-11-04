import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/remote_control/components/remote_control_section/cubit/remote_control_cubit.dart';
import 'package:dry_devil/modules/remote_control/components/remote_control_section/cubit/remote_control_state.dart';
import 'package:dry_devil/modules/remote_control/entities/bt_shell_status.dart';
import 'package:dry_devil/modules/remote_control/services/bt_shell/i_bt_shell_service.dart';
import 'package:dry_devil/modules/remote_control/services/bt_shell/input_output/read_bt_shell_status/read_bt_shell_status_input.dart';
import 'package:dry_devil/modules/remote_control/services/bt_shell/input_output/read_bt_shell_status/read_bt_shell_status_output.dart';
import 'package:dry_devil/modules/remote_control/services/bt_shell/input_output/set_bt_shell_enabled/set_bt_shell_enabled_input.dart';
import 'package:dry_devil/modules/remote_control/services/bt_shell/input_output/set_bt_shell_enabled/set_bt_shell_enabled_output.dart';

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

final class _FakeBtShellService implements IBtShellService {
  ReadBtShellStatusOutput readOutput = const ReadBtShellStatusSuccess(
    _installedOff,
  );
  SetBtShellEnabledOutput setOutput = const SetBtShellEnabledSuccess();

  /// Output returned by the next read triggered after a successful toggle.
  ReadBtShellStatusOutput? readAfterToggle;

  Object? readError;
  Object? setError;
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
    final failure = readError;
    if (failure != null) throw failure;
    return readOutput;
  }

  @override
  Future<SetBtShellEnabledOutput> setEnabled(
    SetBtShellEnabledInput input,
  ) async {
    setCalls.add(input.enabled);
    final gate = setGate;
    if (gate != null) await gate.future;
    final failure = setError;
    if (failure != null) throw failure;
    final next = readAfterToggle;
    if (next != null) {
      readOutput = next;
      readAfterToggle = null;
    }
    return setOutput;
  }
}

void main() {
  group('RemoteControlState', () {
    test('starts empty', () {
      const state = RemoteControlState();

      expect(state.status, isNull);
      expect(state.isLoading, isFalse);
      expect(state.isBusy, isFalse);
      expect(state.error, isNull);
      expect(state.message, isNull);
      expect(state.isAvailable, isFalse);
      expect(state.isOn, isFalse);
      expect(state.props, [null, false, false, null, null]);
    });

    test('derives availability and running state from status', () {
      const available = RemoteControlState(status: _installedOn);

      expect(available.isAvailable, isTrue);
      expect(available.isOn, isTrue);

      const installed = RemoteControlState(status: _installedOff);
      expect(installed.isAvailable, isTrue);
      expect(installed.isOn, isFalse);
    });

    test('copyWith replaces values and keeps omitted ones', () {
      const error = CouldNotExecute('toggle_failed');
      const state = RemoteControlState(
        status: _installedOn,
        error: error,
        message: 'Listo',
      );

      final updated = state.copyWith(isLoading: true, isBusy: true);

      expect(updated.status, _installedOn);
      expect(updated.isLoading, isTrue);
      expect(updated.isBusy, isTrue);
      expect(updated.error, error);
      expect(updated.message, 'Listo');
    });

    test('copyWith clears nullable values with null', () {
      const error = CouldNotExecute('toggle_failed');
      const state = RemoteControlState(
        status: _installedOn,
        error: error,
        message: 'Listo',
      );

      final cleared = state.copyWith(status: null, error: null, message: null);

      expect(cleared.status, isNull);
      expect(cleared.error, isNull);
      expect(cleared.message, isNull);
    });

    test('compares by props', () {
      const first = RemoteControlState(status: _installedOn);
      const second = RemoteControlState(status: _installedOn);

      expect(first, second);
      expect(first.hashCode, second.hashCode);
      expect(first, isNot(const RemoteControlState()));
    });
  });

  group('RemoteControlCubit', () {
    test('starts empty', () async {
      final cubit = RemoteControlCubit(service: _FakeBtShellService());
      addTearDown(cubit.close);

      expect(cubit.state, const RemoteControlState());
    });

    test('load emits loading then the read status', () async {
      final gate = Completer<void>();
      final service = _FakeBtShellService()
        ..readOutput = const ReadBtShellStatusSuccess(_installedOn)
        ..readGate = gate;
      final cubit = RemoteControlCubit(service: service);
      addTearDown(cubit.close);

      final pending = cubit.load();
      expect(cubit.state.isLoading, isTrue);
      expect(cubit.state.error, isNull);

      gate.complete();
      await pending;

      expect(service.readCalls, 1);
      expect(cubit.state.status, _installedOn);
      expect(cubit.state.isLoading, isFalse);
      expect(cubit.state.isOn, isTrue);
    });

    test('load maps a failure into the error field', () async {
      const error = CouldNotExecute('bt_shell_status_failed');
      final service = _FakeBtShellService()
        ..readOutput = const ReadBtShellStatusFailed(error);
      final cubit = RemoteControlCubit(service: service);
      addTearDown(cubit.close);

      await cubit.load();

      expect(cubit.state.error, error);
      expect(cubit.state.isLoading, isFalse);
      expect(cubit.state.status, isNull);
    });

    test('load normalizes a thrown exception', () async {
      final service = _FakeBtShellService()..readError = StateError('boom');
      final cubit = RemoteControlCubit(service: service);
      addTearDown(cubit.close);

      await cubit.load();

      expect(cubit.state.error, isA<UnexpectedError>());
      expect(cubit.state.isLoading, isFalse);
    });

    test('toggle is ignored while the unit is not available', () async {
      final service = _FakeBtShellService();
      final cubit = RemoteControlCubit(service: service);
      addTearDown(cubit.close);

      await cubit.toggle(true);

      expect(service.setCalls, isEmpty);
      expect(cubit.state.isBusy, isFalse);
      expect(cubit.state, const RemoteControlState());
    });

    test('toggle enables and re-reads the real state', () async {
      final service = _FakeBtShellService()
        ..readAfterToggle = const ReadBtShellStatusSuccess(_installedOn);
      final cubit = RemoteControlCubit(service: service);
      addTearDown(cubit.close);

      await cubit.load();
      await cubit.toggle(true);

      expect(service.setCalls, [true]);
      expect(service.readCalls, 2);
      expect(cubit.state.isOn, isTrue);
      expect(cubit.state.isBusy, isFalse);
      expect(cubit.state.error, isNull);
    });

    test('toggle disables and re-reads the real state', () async {
      final service = _FakeBtShellService()
        ..readOutput = const ReadBtShellStatusSuccess(_installedOn)
        ..readAfterToggle = const ReadBtShellStatusSuccess(_installedOff);
      final cubit = RemoteControlCubit(service: service);
      addTearDown(cubit.close);

      await cubit.load();
      await cubit.toggle(false);

      expect(service.setCalls, [false]);
      expect(cubit.state.isOn, isFalse);
      expect(cubit.state.isBusy, isFalse);
    });

    test('toggle maps a failure and clears the busy flag', () async {
      const error = CouldNotExecute('bt_shell_toggle_failed');
      final service = _FakeBtShellService()
        ..readOutput = const ReadBtShellStatusSuccess(_installedOff)
        ..setOutput = const SetBtShellEnabledFailed(error);
      final cubit = RemoteControlCubit(service: service);
      addTearDown(cubit.close);

      await cubit.load();
      await cubit.toggle(true);

      expect(service.setCalls, [true]);
      expect(service.readCalls, 1);
      expect(cubit.state.error, error);
      expect(cubit.state.isBusy, isFalse);
    });

    test('toggle is ignored while a request is in flight', () async {
      final gate = Completer<void>();
      final service = _FakeBtShellService()..setGate = gate;
      final cubit = RemoteControlCubit(service: service);
      addTearDown(cubit.close);

      await cubit.load();
      final pending = cubit.toggle(true);
      expect(cubit.state.isBusy, isTrue);

      await cubit.toggle(false);
      expect(service.setCalls, [true]);

      gate.complete();
      await pending;

      expect(cubit.state.isBusy, isFalse);
    });

    test('toggle maps a failed re-read after a successful set', () async {
      const error = CouldNotExecute('bt_shell_status_failed');
      final service = _FakeBtShellService()
        ..readAfterToggle = const ReadBtShellStatusFailed(error);
      final cubit = RemoteControlCubit(service: service);
      addTearDown(cubit.close);

      await cubit.load();
      await cubit.toggle(true);

      expect(service.setCalls, [true]);
      expect(cubit.state.error, error);
      expect(cubit.state.isBusy, isFalse);
      expect(cubit.state.status, _installedOff);
    });

    test('toggle normalizes a thrown exception', () async {
      final service = _FakeBtShellService()
        ..readOutput = const ReadBtShellStatusSuccess(_installedOff)
        ..setError = StateError('boom');
      final cubit = RemoteControlCubit(service: service);
      addTearDown(cubit.close);

      await cubit.load();
      await cubit.toggle(true);

      expect(cubit.state.error, isA<UnexpectedError>());
      expect(cubit.state.isBusy, isFalse);
    });
  });
}
