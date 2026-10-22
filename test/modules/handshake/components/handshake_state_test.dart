import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/handshake/components/handshake_history_panel/cubit/handshake_history_state.dart';
import 'package:dry_devil/modules/handshake/components/handshake_panel/cubit/handshake_state.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_record.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_step.dart';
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
    expect(initial, const HandshakeState.initial());

    final confirm = initial.copyWith(
      step: HandshakeStep.confirm,
      config: initial.config.copyWith(
        interfaceName: 'wlan1',
        target: _target,
      ),
    );
    expect(confirm.hasPrevious, isTrue);
    expect(confirm.canGoNext, isFalse);

    final options = confirm.copyWith(step: HandshakeStep.options);
    expect(options.canGoNext, isTrue);

    final target = confirm.copyWith(
      step: HandshakeStep.target,
      config: confirm.config.copyWith(target: null),
    );
    expect(target.canGoNext, isFalse);
    expect(target.canExecute, isFalse);
    expect(confirm, isNot(initial));
    expect(confirm, isNot(options));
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
    expect(
      HandshakeHistoryLoading(),
      HandshakeHistoryLoading(),
    );
    expect(
      const HandshakeHistoryLoaded([]),
      const HandshakeHistoryLoaded([]),
    );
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
