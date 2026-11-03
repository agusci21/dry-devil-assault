import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/power/components/power_dial/cubit/power_cubit.dart';
import 'package:dry_devil/modules/power/components/power_dial/cubit/power_state.dart';
import 'package:dry_devil/modules/power/entities/power_action.dart';
import 'package:dry_devil/modules/power/services/power/i_power_service.dart';
import 'package:dry_devil/modules/power/services/power/input_output/run_power_action/run_power_action_input.dart';
import 'package:dry_devil/modules/power/services/power/input_output/run_power_action/run_power_action_output.dart';

final class _FakePowerService implements IPowerService {
  _FakePowerService({this.output = const RunPowerActionSuccess(), this.gate});

  final RunPowerActionOutput output;
  final Completer<void>? gate;
  final List<PowerAction> actions = [];

  @override
  Future<RunPowerActionOutput> runPowerAction(RunPowerActionInput input) async {
    actions.add(input.action);
    final pending = gate;
    if (pending != null) await pending.future;
    return output;
  }
}

void main() {
  group('PowerCubit', () {
    test('starts idle', () {
      final cubit = PowerCubit(service: _FakePowerService());

      expect(cubit.state, const PowerIdle());
      expect(cubit.state, isA<PowerIdle>());
    });

    test('emits running on success and stays running', () async {
      final service = _FakePowerService();
      final cubit = PowerCubit(service: service);

      await cubit.requestAction(PowerAction.shutdown);

      expect(cubit.state, const PowerRunning(PowerAction.shutdown));
      expect(service.actions, [PowerAction.shutdown]);
    });

    test('restartApp emits running and returns to idle', () async {
      final gate = Completer<void>();
      final service = _FakePowerService(gate: gate);
      final cubit = PowerCubit(service: service);

      final pending = cubit.requestAction(PowerAction.restartApp);
      expect(cubit.state, const PowerRunning(PowerAction.restartApp));

      gate.complete();
      await pending;

      expect(cubit.state, const PowerIdle());
      expect(service.actions, [PowerAction.restartApp]);
    });

    test('emits failed when the service fails', () async {
      const error = CouldNotExecute('power_action_failed');
      final cubit = PowerCubit(
        service: _FakePowerService(output: const RunPowerActionFailed(error)),
      );

      await cubit.requestAction(PowerAction.reboot);

      expect(cubit.state, const PowerFailed(error));
      expect((cubit.state as PowerFailed).error.code, 'power_action_failed');
    });

    test('ignores reentrant requests while running', () async {
      final gate = Completer<void>();
      final service = _FakePowerService(gate: gate);
      final cubit = PowerCubit(service: service);

      final first = cubit.requestAction(PowerAction.shutdown);
      expect(cubit.state, const PowerRunning(PowerAction.shutdown));

      await cubit.requestAction(PowerAction.reboot);

      expect(service.actions, [PowerAction.shutdown]);

      gate.complete();
      await first;
      expect(cubit.state, const PowerRunning(PowerAction.shutdown));
    });

    test('dismissError returns to idle only from a failure', () async {
      const error = CouldNotExecute('power_action_failed');
      final cubit = PowerCubit(
        service: _FakePowerService(output: const RunPowerActionFailed(error)),
      );

      cubit.dismissError();
      expect(cubit.state, const PowerIdle());

      await cubit.requestAction(PowerAction.shutdown);
      expect(cubit.state, const PowerFailed(error));

      cubit.dismissError();
      expect(cubit.state, const PowerIdle());
    });

    test('dispose closes the cubit', () async {
      final cubit = PowerCubit(service: _FakePowerService());

      await cubit.dispose();

      expect(cubit.isClosed, isTrue);
    });
  });
}
