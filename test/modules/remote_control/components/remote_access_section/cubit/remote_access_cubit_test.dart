import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/integrations/network/i_local_address_source.dart';
import 'package:dry_devil/modules/remote_control/components/remote_access_section/cubit/remote_access_cubit.dart';
import 'package:dry_devil/modules/remote_control/components/remote_access_section/cubit/remote_access_state.dart';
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

const RemoteAccessConfig _off = RemoteAccessConfig();
const RemoteAccessConfig _on = RemoteAccessConfig(
  enabled: true,
  httpPort: 8766,
  httpsPort: 8767,
);

const RemoteApiStatus _runningStatus = RemoteApiStatus(
  running: true,
  port: 8766,
  scheme: 'http',
  config: _on,
);

final class _FakeRuntime implements IRemoteAccessRuntime {
  RemoteApiStatusOutput statusOutput = const RemoteApiStatusSuccess(
    RemoteApiStatus(),
  );
  RemoteApiStatusOutput applyOutput = const RemoteApiStatusSuccess(
    RemoteApiStatus(),
  );
  RemoteApiStatusOutput stopOutput = const RemoteApiStatusSuccess(
    RemoteApiStatus(),
  );
  Object? statusError;
  Object? applyError;
  Object? stopError;
  Completer<void>? statusGate;
  Completer<void>? applyGate;
  int statusCalls = 0;
  int stopCalls = 0;
  final List<RemoteAccessConfig> applied = <RemoteAccessConfig>[];

  @override
  Future<RemoteApiStatusOutput> status(RemoteApiStatusInput input) async {
    statusCalls++;
    final gate = statusGate;
    if (gate != null) await gate.future;
    final failure = statusError;
    if (failure != null) throw failure;
    return statusOutput;
  }

  @override
  Future<RemoteApiStatusOutput> apply(ApplyRemoteAccessInput input) async {
    applied.add(input.config);
    final gate = applyGate;
    if (gate != null) await gate.future;
    final failure = applyError;
    if (failure != null) throw failure;
    return applyOutput;
  }

  @override
  Future<RemoteApiStatusOutput> stop(StopRemoteAccessInput input) async {
    stopCalls++;
    final failure = stopError;
    if (failure != null) throw failure;
    return stopOutput;
  }
}

final class _FakeAddressSource implements ILocalAddressSource {
  String? address = '192.168.1.50';
  Object? failure;
  int calls = 0;

  @override
  Future<String?> primaryAddress() async {
    calls++;
    if (failure != null) throw failure!;
    return address;
  }
}

final class _FakeRemoteAccessService implements IRemoteAccessService {
  RegenerateTokenOutput regenerateOutput = const RegenerateTokenSuccess(_off);
  Object? regenerateError;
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
    final failure = regenerateError;
    if (failure != null) throw failure;
    return regenerateOutput;
  }
}

void main() {
  group('RemoteAccessState', () {
    test('starts stopped and empty', () {
      const state = RemoteAccessState();

      expect(state.config, _off);
      expect(state.status, isNull);
      expect(state.isLoading, isFalse);
      expect(state.isBusy, isFalse);
      expect(state.saved, isFalse);
      expect(state.error, isNull);
      expect(state.isRunning, isFalse);
      expect(state.port, isNull);
      expect(state.scheme, isNull);
      expect(state.props, [_off, '10.42.0.1', null, false, false, false, null]);
    });

    test('derives the listener fields from status', () {
      const state = RemoteAccessState(status: _runningStatus);

      expect(state.isRunning, isTrue);
      expect(state.port, 8766);
      expect(state.scheme, 'http');
    });

    test('copyWith replaces values and keeps omitted ones', () {
      const error = CouldNotExecute('apply_failed');
      const state = RemoteAccessState(
        status: _runningStatus,
        error: error,
        saved: true,
      );

      final updated = state.copyWith(
        config: _on,
        isLoading: true,
        isBusy: true,
      );

      expect(updated.config, _on);
      expect(updated.status, _runningStatus);
      expect(updated.isLoading, isTrue);
      expect(updated.isBusy, isTrue);
      expect(updated.saved, isTrue);
      expect(updated.error, error);
    });

    test('copyWith clears status and error', () {
      const error = CouldNotExecute('apply_failed');
      const state = RemoteAccessState(status: _runningStatus, error: error);

      final cleared = state.copyWith(status: null, clearError: true);

      expect(cleared.status, isNull);
      expect(cleared.error, isNull);
      expect(cleared.isRunning, isFalse);
    });

    test('copyWith replaces the error explicitly', () {
      const first = CouldNotExecute('first');
      const second = CouldNotExecute('second');
      const state = RemoteAccessState(error: first);

      expect(state.copyWith(error: second).error, second);
      expect(state.copyWith(error: null).error, isNull);
    });

    test('compares by props', () {
      const first = RemoteAccessState(status: _runningStatus);
      const second = RemoteAccessState(status: _runningStatus);

      expect(first, second);
      expect(first.hashCode, second.hashCode);
      expect(first, isNot(const RemoteAccessState()));
    });
  });

  group('RemoteAccessCubit', () {
    late _FakeRuntime runtime;
    late _FakeRemoteAccessService service;
    late _FakeAddressSource addressSource;
    late RemoteAccessCubit cubit;

    setUp(() {
      runtime = _FakeRuntime();
      service = _FakeRemoteAccessService();
      addressSource = _FakeAddressSource();
      cubit = RemoteAccessCubit(
        runtime: runtime,
        service: service,
        addressSource: addressSource,
      );
    });

    tearDown(() => cubit.close());

    test('starts empty', () {
      expect(cubit.state, const RemoteAccessState());
    });

    test('load emits loading then the listener status', () async {
      final gate = Completer<void>();
      runtime
        ..statusOutput = const RemoteApiStatusSuccess(_runningStatus)
        ..statusGate = gate;

      final pending = cubit.load();
      expect(cubit.state.isLoading, isTrue);
      expect(cubit.state.error, isNull);

      gate.complete();
      await pending;

      expect(runtime.statusCalls, 1);
      expect(cubit.state.config, _on);
      expect(cubit.state.isRunning, isTrue);
      expect(cubit.state.port, 8766);
      expect(cubit.state.scheme, 'http');
      expect(cubit.state.isLoading, isFalse);
      expect(cubit.state.saved, isFalse);
      expect(cubit.state.host, '192.168.1.50');
    });

    test(
      'load falls back to the field host when the address is null',
      () async {
        addressSource.address = null;
        runtime.statusOutput = const RemoteApiStatusSuccess(_runningStatus);

        await cubit.load();

        expect(cubit.state.host, RemoteAccessState.defaultHost);
      },
    );

    test('load falls back to the field host when the source throws', () async {
      addressSource.failure = StateError('no network');
      runtime.statusOutput = const RemoteApiStatusSuccess(_runningStatus);

      await cubit.load();

      expect(cubit.state.host, RemoteAccessState.defaultHost);
      expect(cubit.state.error, isNull);
    });

    test('load maps a failure', () async {
      const error = CouldNotExecute('remote_access_read_failed');
      runtime.statusOutput = const RemoteApiStatusFailed(error);

      await cubit.load();

      expect(cubit.state.error, error);
      expect(cubit.state.isLoading, isFalse);
    });

    test('load normalizes a thrown exception', () async {
      runtime.statusError = StateError('boom');

      await cubit.load();

      expect(cubit.state.error, isA<UnexpectedError>());
      expect(cubit.state.isLoading, isFalse);
    });

    test('load is ignored while busy', () async {
      final gate = Completer<void>();
      runtime.applyGate = gate;

      final pending = cubit.toggleEnabled(true);
      expect(cubit.state.isBusy, isTrue);

      await cubit.load();
      expect(runtime.statusCalls, 0);
      expect(cubit.state.isLoading, isFalse);

      gate.complete();
      await pending;
    });

    test('toggleEnabled applies the enabled flag', () async {
      runtime.applyOutput = const RemoteApiStatusSuccess(_runningStatus);

      await cubit.toggleEnabled(true);

      expect(runtime.applied.single.enabled, isTrue);
      expect(cubit.state.config, _on);
      expect(cubit.state.isRunning, isTrue);
      expect(cubit.state.saved, isTrue);
      expect(cubit.state.isBusy, isFalse);
    });

    test('toggleHttps applies the https flag', () async {
      await cubit.toggleHttps(true);

      expect(runtime.applied.single.httpsEnabled, isTrue);
      expect(cubit.state.isBusy, isFalse);
    });

    test('toggleAuth applies the auth flag', () async {
      await cubit.toggleAuth(false);

      expect(runtime.applied.single.authEnabled, isFalse);
      expect(cubit.state.isBusy, isFalse);
    });

    test('toggles are ignored while a request is in flight', () async {
      final gate = Completer<void>();
      runtime.applyGate = gate;

      final pending = cubit.toggleEnabled(true);
      expect(cubit.state.isBusy, isTrue);

      await cubit.toggleHttps(true);
      await cubit.toggleAuth(false);

      expect(runtime.applied, hasLength(1));
      expect(runtime.applied.single.enabled, isTrue);

      gate.complete();
      await pending;
      expect(cubit.state.isBusy, isFalse);
    });

    test('apply persists the current configuration', () async {
      runtime.applyOutput = const RemoteApiStatusSuccess(_runningStatus);
      await cubit.toggleEnabled(true);

      runtime.applied.clear();
      await cubit.apply();

      expect(runtime.applied.single, _on);
      expect(cubit.state.saved, isTrue);
      expect(cubit.state.isBusy, isFalse);
    });

    test('apply maps a failure', () async {
      const error = CouldNotExecute('control_bind_failed');
      runtime.applyOutput = const RemoteApiStatusFailed(error);

      await cubit.apply();

      expect(cubit.state.error, error);
      expect(cubit.state.saved, isFalse);
      expect(cubit.state.isBusy, isFalse);
    });

    test('apply normalizes a thrown exception', () async {
      runtime.applyError = StateError('boom');

      await cubit.apply();

      expect(cubit.state.error, isA<UnexpectedError>());
      expect(cubit.state.isBusy, isFalse);
    });

    test('apply is ignored while loading', () async {
      final gate = Completer<void>();
      runtime.statusGate = gate;

      final pending = cubit.load();
      await cubit.apply();

      expect(runtime.applied, isEmpty);

      gate.complete();
      await pending;
    });

    test('regenerateToken persists a new token while stopped', () async {
      final renewed = _on.copyWith(token: 'new-token');
      service.regenerateOutput = RegenerateTokenSuccess(renewed);

      await cubit.regenerateToken();

      expect(service.regenerateCalls, 1);
      expect(runtime.applied, isEmpty);
      expect(cubit.state.config, renewed);
      expect(cubit.state.saved, isTrue);
      expect(cubit.state.isBusy, isFalse);
    });

    test('regenerateToken re-applies while running', () async {
      runtime.statusOutput = const RemoteApiStatusSuccess(_runningStatus);
      await cubit.load();

      final renewed = _on.copyWith(token: 'new-token');
      service.regenerateOutput = RegenerateTokenSuccess(renewed);
      runtime.applyOutput = RemoteApiStatusSuccess(
        RemoteApiStatus(
          running: true,
          port: 8766,
          scheme: 'http',
          config: renewed,
        ),
      );

      await cubit.regenerateToken();

      expect(runtime.applied.single, renewed);
      expect(cubit.state.config.token, 'new-token');
      expect(cubit.state.saved, isTrue);
      expect(cubit.state.isRunning, isTrue);
      expect(cubit.state.isBusy, isFalse);
    });

    test('regenerateToken maps a failed re-apply', () async {
      runtime.statusOutput = const RemoteApiStatusSuccess(_runningStatus);
      await cubit.load();

      const error = CouldNotExecute('control_bind_failed');
      final renewed = _on.copyWith(token: 'new-token');
      service.regenerateOutput = RegenerateTokenSuccess(renewed);
      runtime.applyOutput = const RemoteApiStatusFailed(error);

      await cubit.regenerateToken();

      expect(cubit.state.error, error);
      expect(cubit.state.config.token, 'new-token');
      expect(cubit.state.isBusy, isFalse);
    });

    test('regenerateToken maps a failure', () async {
      const error = CouldNotExecute('token_generation_failed');
      service.regenerateOutput = const RegenerateTokenFailed(error);

      await cubit.regenerateToken();

      expect(cubit.state.error, error);
      expect(cubit.state.saved, isFalse);
      expect(cubit.state.isBusy, isFalse);
    });

    test('regenerateToken normalizes a thrown exception', () async {
      service.regenerateError = StateError('boom');

      await cubit.regenerateToken();

      expect(cubit.state.error, isA<UnexpectedError>());
      expect(cubit.state.isBusy, isFalse);
    });

    test('regenerateToken is ignored while a request is in flight', () async {
      final gate = Completer<void>();
      service.regenerateGate = gate;

      final pending = cubit.regenerateToken();
      expect(cubit.state.isBusy, isTrue);

      await cubit.regenerateToken();
      expect(service.regenerateCalls, 1);

      gate.complete();
      await pending;
      expect(cubit.state.isBusy, isFalse);
    });
  });
}
