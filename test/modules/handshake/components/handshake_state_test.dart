import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/handshake/components/handshake_history_panel/cubit/handshake_history_state.dart';
import 'package:dry_devil/modules/handshake/components/handshake_panel/cubit/handshake_state.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_backend.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_config.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_injection_status.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_record.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_step.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_tool_info.dart';
import 'package:dry_devil/modules/handshake/entities/hcx_command.dart';
import 'package:dry_devil/modules/handshake/entities/wifi_access_point.dart';

const _target = WifiAccessPoint(
  bssid: 'aa:bb:cc:dd:ee:ff',
  ssid: 'MiRed',
  channel: 6,
  frequencyMhz: 2437,
  signalDbm: -45,
);

void main() {
  test('state getters and copyWith sentinels', () {
    const initial = HandshakeState.initial();
    expect(initial.hasPrevious, isFalse);
    expect(initial.canGoNext, isFalse);
    expect(initial.canExecute, isFalse);
    expect(initial.privilegeWarning, isNull);
    expect(initial.injectionStatus, isNull);
    expect(initial, const HandshakeState.initial());

    final confirm = initial.copyWith(
      step: HandshakeStep.confirm,
      config: initial.config.copyWith(interfaceName: 'wlan1', target: _target),
    );
    expect(confirm.hasPrevious, isTrue);
    expect(confirm.canGoNext, isFalse);

    final options = confirm.copyWith(step: HandshakeStep.options);
    expect(options.canGoNext, isTrue);

    final target = confirm.copyWith(
      step: HandshakeStep.target,
      backend: HandshakeBackend.airmon,
      config: confirm.config.copyWith(target: null),
    );
    expect(target.config.hasTarget, isFalse);
    expect(target.canGoNext, isTrue);
    expect(target.canExecute, isFalse);
    expect(confirm, isNot(initial));
    expect(confirm, isNot(options));
  });

  test('allows executing a global capture without a target', () {
    const toolInfo = HandshakeToolInfo(
      convertToolVersion: 'hcxpcapngtool 7.0.1',
      airmonAvailable: true,
      airodumpAvailable: true,
      availableBackends: [HandshakeBackend.airmon],
    );
    final state = HandshakeState.initial().copyWith(
      environmentKnown: true,
      toolInfo: toolInfo,
      backend: HandshakeBackend.airmon,
      isRoot: true,
      step: HandshakeStep.confirm,
      command: const HcxCommand(
        executable: 'airodump-ng',
        arguments: [],
        summary: 'global',
      ),
      config: const HandshakeConfig(interfaceName: 'wlan1'),
    );
    expect(state.config.hasTarget, isFalse);
    expect(state.canExecute, isTrue);
  });

  test('copyWith keeps and clears the injection status', () {
    const status = HandshakeInjectionStatus(
      phase: HandshakeInjectionPhase.retrying,
      message: 'Reintentando deauth',
    );
    final initial = const HandshakeState.initial();
    final withStatus = initial.copyWith(injectionStatus: status);
    expect(withStatus.injectionStatus, status);
    expect(withStatus.copyWith().injectionStatus, status);
    expect(withStatus.copyWith(injectionStatus: null).injectionStatus, isNull);
    expect(withStatus, isNot(initial));
  });

  test('root warning and execution requirements', () {
    final state = HandshakeState.initial().copyWith(
      environmentKnown: true,
      isRoot: false,
      step: HandshakeStep.confirm,
    );
    expect(state.privilegeWarning, contains('root'));
    expect(state.canExecute, isFalse);
  });

  test('history states compare by value', () {
    expect(HandshakeHistoryInitial(), HandshakeHistoryInitial());
    expect(HandshakeHistoryLoading(), HandshakeHistoryLoading());
    expect(const HandshakeHistoryLoaded([]), const HandshakeHistoryLoaded([]));
    expect(
      HandshakeHistoryLoaded([
        HandshakeRecord(
          id: '1',
          interfaceName: 'wlan1',
          outcome: HandshakeOutcome.completed,
          passive: true,
          startedAt: DateTime.utc(2026),
          finishedAt: DateTime.utc(2026, 1, 2),
          duration: const Duration(minutes: 1),
        ),
      ]),
      isNot(const HandshakeHistoryLoaded([])),
    );
    expect(
      const HandshakeHistoryFailed(GenericError()),
      const HandshakeHistoryFailed(GenericError()),
    );
    expect(
      const HandshakeHistoryFailed(GenericError()),
      isNot(const HandshakeHistoryFailed(CouldNotExecute('x'))),
    );
  });
}
