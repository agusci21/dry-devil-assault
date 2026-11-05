import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/wifi_hotspot/components/hotspot_panel/cubit/hotspot_cubit.dart';
import 'package:dry_devil/modules/wifi_hotspot/components/hotspot_panel/cubit/hotspot_state.dart';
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

  Object? readError;
  Object? setEnabledError;
  Object? setHiddenError;
  Object? regenerateError;

  Completer<void>? readGate;
  Completer<void>? enabledGate;
  Completer<void>? hiddenGate;
  Completer<void>? regenerateGate;

  int readCalls = 0;
  final List<bool> enabledValues = <bool>[];
  final List<bool> hiddenValues = <bool>[];
  int regenerateCalls = 0;

  @override
  Future<ReadHotspotStatusOutput> readStatus(
    ReadHotspotStatusInput input,
  ) async {
    readCalls++;
    final readWaiter = readGate;
    if (readWaiter != null) await readWaiter.future;
    final error = readError;
    if (error != null) throw error;
    return readOutput;
  }

  @override
  Future<SetHotspotEnabledOutput> setEnabled(
    SetHotspotEnabledInput input,
  ) async {
    enabledValues.add(input.enabled);
    final enabledWaiter = enabledGate;
    if (enabledWaiter != null) await enabledWaiter.future;
    final error = setEnabledError;
    if (error != null) throw error;
    return setEnabledOutput;
  }

  @override
  Future<SetHotspotHiddenOutput> setHidden(SetHotspotHiddenInput input) async {
    hiddenValues.add(input.hidden);
    await hiddenGate?.future;
    final error = setHiddenError;
    if (error != null) throw error;
    return setHiddenOutput;
  }

  @override
  Future<RegenerateCredentialsOutput> regenerateCredentials(
    RegenerateCredentialsInput input,
  ) async {
    regenerateCalls++;
    await regenerateGate?.future;
    final error = regenerateError;
    if (error != null) throw error;
    return regenerateOutput;
  }
}

void main() {
  group('HotspotState', () {
    test('starts empty and stopped', () {
      const state = HotspotState();

      expect(state.status, isNull);
      expect(state.isLoading, isFalse);
      expect(state.isBusy, isFalse);
      expect(state.saved, isFalse);
      expect(state.error, isNull);
      expect(state.isRunning, isFalse);
      expect(state.props, [null, false, false, false, null]);
    });

    test('copyWith replaces values and clearError removes the error', () {
      const error = CouldNotExecute('read_failed');
      const state = HotspotState();
      final updated = state.copyWith(
        status: _running,
        isLoading: true,
        isBusy: true,
        saved: true,
        error: error,
      );

      expect(updated.status, _running);
      expect(updated.isLoading, isTrue);
      expect(updated.isBusy, isTrue);
      expect(updated.saved, isTrue);
      expect(updated.error, error);
      expect(updated.isRunning, isTrue);

      final cleared = updated.copyWith(clearError: true);
      expect(cleared.error, isNull);
      expect(cleared.status, _running);
    });

    test('copyWith keeps the existing status when omitted', () {
      const state = HotspotState(status: _running, error: CouldNotExecute('x'));
      final updated = state.copyWith(isLoading: true);

      expect(updated.status, _running);
      expect(updated.error, const CouldNotExecute('x'));
    });
  });

  group('HotspotCubit', () {
    test('load stores the runtime status', () async {
      final service = _FakeHotspotService();
      final cubit = HotspotCubit(service: service);
      addTearDown(cubit.close);

      await cubit.load();

      expect(service.readCalls, 1);
      expect(cubit.state.status, _running);
      expect(cubit.state.isRunning, isTrue);
      expect(cubit.state.isLoading, isFalse);
      expect(cubit.state.saved, isFalse);
      expect(cubit.state.error, isNull);
    });

    test('load maps a failed output and keeps the previous status', () async {
      final service = _FakeHotspotService();
      final cubit = HotspotCubit(service: service);
      addTearDown(cubit.close);
      await cubit.load();

      service.readOutput = const ReadHotspotStatusFailed(
        CouldNotExecute('read_failed'),
      );
      await cubit.load();

      expect(cubit.state.status, _running);
      expect(cubit.state.isLoading, isFalse);
      expect(cubit.state.error, const CouldNotExecute('read_failed'));
    });

    test('load converts exceptions to UnexpectedError', () async {
      final service = _FakeHotspotService()..readError = StateError('boom');
      final cubit = HotspotCubit(service: service);
      addTearDown(cubit.close);

      await cubit.load();

      expect(cubit.state.isLoading, isFalse);
      expect(cubit.state.error, isA<UnexpectedError>());
    });

    test('load ignores reentry while a read is in flight', () async {
      final gate = Completer<void>();
      final service = _FakeHotspotService()..readGate = gate;
      final cubit = HotspotCubit(service: service);
      addTearDown(cubit.close);

      final first = cubit.load();
      await Future<void>.value();
      await cubit.load();
      expect(service.readCalls, 1);

      gate.complete();
      await first;
      expect(cubit.state.status, _running);
    });

    test('toggleEnabled starts the hotspot and marks it saved', () async {
      final service = _FakeHotspotService();
      final cubit = HotspotCubit(service: service);
      addTearDown(cubit.close);
      await cubit.load();

      await cubit.toggleEnabled(true);

      expect(service.enabledValues, [true]);
      expect(cubit.state.isBusy, isFalse);
      expect(cubit.state.saved, isTrue);
      expect(cubit.state.status, _stopped);
      expect(cubit.state.error, isNull);
    });

    test('toggleEnabled maps failures and exceptions', () async {
      final service = _FakeHotspotService();
      final cubit = HotspotCubit(service: service);
      addTearDown(cubit.close);
      await cubit.load();

      service.setEnabledOutput = const SetHotspotEnabledFailed(
        CouldNotExecute('toggle_failed'),
      );
      await cubit.toggleEnabled(false);
      expect(cubit.state.error, const CouldNotExecute('toggle_failed'));

      service.setEnabledError = StateError('boom');
      await cubit.toggleEnabled(false);
      expect(cubit.state.error, isA<UnexpectedError>());
      expect(cubit.state.isBusy, isFalse);
    });

    test('toggleEnabled is guarded without status and while busy', () async {
      final service = _FakeHotspotService();
      final cubit = HotspotCubit(service: service);
      addTearDown(cubit.close);

      await cubit.toggleEnabled(true);
      expect(service.enabledValues, isEmpty);

      await cubit.load();
      final gate = Completer<void>();
      service.enabledGate = gate;
      final first = cubit.toggleEnabled(true);
      await Future<void>.value();
      await cubit.toggleEnabled(false);
      expect(service.enabledValues, [true]);

      gate.complete();
      await first;
    });

    test('toggleHidden updates the config and keeps runtime fields', () async {
      final service = _FakeHotspotService();
      final cubit = HotspotCubit(service: service);
      addTearDown(cubit.close);
      await cubit.load();

      await cubit.toggleHidden(true);

      expect(service.hiddenValues, [true]);
      expect(cubit.state.status?.config.hidden, isTrue);
      expect(cubit.state.status?.running, isTrue);
      expect(cubit.state.status?.hasSsh, isTrue);
      expect(cubit.state.saved, isTrue);
    });

    test('toggleHidden maps failures, exceptions and guards', () async {
      final service = _FakeHotspotService();
      final cubit = HotspotCubit(service: service);
      addTearDown(cubit.close);

      await cubit.toggleHidden(true);
      expect(service.hiddenValues, isEmpty);

      await cubit.load();
      service.setHiddenOutput = const SetHotspotHiddenFailed(
        CouldNotExecute('hidden_failed'),
      );
      await cubit.toggleHidden(true);
      expect(cubit.state.error, const CouldNotExecute('hidden_failed'));

      service.setHiddenError = StateError('boom');
      await cubit.toggleHidden(true);
      expect(cubit.state.error, isA<UnexpectedError>());

      final gate = Completer<void>();
      service.hiddenGate = gate;
      final first = cubit.toggleHidden(false);
      await Future<void>.value();
      await cubit.toggleHidden(true);
      expect(service.hiddenValues, [true, true, false]);

      gate.complete();
      await first;
    });

    test('regenerate replaces credentials and marks it saved', () async {
      final service = _FakeHotspotService();
      final cubit = HotspotCubit(service: service);
      addTearDown(cubit.close);
      await cubit.load();

      await cubit.regenerate();

      expect(service.regenerateCalls, 1);
      expect(cubit.state.status?.config.ssid, 'dry-devil-new');
      expect(cubit.state.status?.running, isTrue);
      expect(cubit.state.status?.hasSsh, isTrue);
      expect(cubit.state.saved, isTrue);
      expect(cubit.state.isBusy, isFalse);
    });

    test('regenerate maps failures, exceptions and guards', () async {
      final service = _FakeHotspotService();
      final cubit = HotspotCubit(service: service);
      addTearDown(cubit.close);

      await cubit.regenerate();
      expect(service.regenerateCalls, 0);

      await cubit.load();
      service.regenerateOutput = const RegenerateCredentialsFailed(
        CouldNotExecute('regenerate_failed'),
      );
      await cubit.regenerate();
      expect(cubit.state.error, const CouldNotExecute('regenerate_failed'));

      service.regenerateError = StateError('boom');
      await cubit.regenerate();
      expect(cubit.state.error, isA<UnexpectedError>());

      final gate = Completer<void>();
      service.regenerateGate = gate;
      final first = cubit.regenerate();
      await Future<void>.value();
      await cubit.regenerate();
      expect(service.regenerateCalls, 3);

      gate.complete();
      await first;
    });

    test(
      'clearError removes the last error and is a no-op when empty',
      () async {
        final service = _FakeHotspotService()
          ..readOutput = const ReadHotspotStatusFailed(CouldNotExecute('x'));
        final cubit = HotspotCubit(service: service);
        addTearDown(cubit.close);

        cubit.clearError();
        expect(cubit.state.error, isNull);

        await cubit.load();
        expect(cubit.state.error, const CouldNotExecute('x'));

        cubit.clearError();
        expect(cubit.state.error, isNull);
      },
    );
  });
}
