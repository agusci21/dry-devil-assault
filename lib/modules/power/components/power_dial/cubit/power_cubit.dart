import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:dry_devil/modules/power/components/power_dial/cubit/power_state.dart';
import 'package:dry_devil/modules/power/entities/power_action.dart';
import 'package:dry_devil/modules/power/services/power/i_power_service.dart';
import 'package:dry_devil/modules/power/services/power/input_output/run_power_action/run_power_action_input.dart';
import 'package:dry_devil/modules/power/services/power/input_output/run_power_action/run_power_action_output.dart';

/// Coordinates shutdown/reboot/app-restart requests and exposes them as UI
/// state.
///
/// A host shutdown or reboot keeps [PowerRunning] after success because the
/// machine is already going down. An app restart returns to [PowerIdle] once
/// `systemd` has accepted the command.
final class PowerCubit extends Cubit<PowerState> {
  PowerCubit({required IPowerService service})
    : _service = service,
      super(const PowerIdle());

  final IPowerService _service;

  /// Requests [action]. Ignored while another action is running to avoid
  /// firing `systemctl` twice.
  Future<void> requestAction(PowerAction action) async {
    if (state is PowerRunning) return;

    emit(PowerRunning(action));
    final output = await _service.runPowerAction(RunPowerActionInput(action));
    switch (output) {
      case RunPowerActionSuccess():
        // The host is shutting down or rebooting: keep [PowerRunning]. An app
        // restart leaves the UI alive until systemd restarts the unit, so it
        // returns to idle.
        if (action == PowerAction.restartApp) {
          emit(const PowerIdle());
        }
      case RunPowerActionFailed(:final error):
        emit(PowerFailed(error));
    }
  }

  /// Clears a failure so the operator can try another action.
  void dismissError() {
    if (state is PowerFailed) {
      emit(const PowerIdle());
    }
  }

  /// Releases the cubit. Alias of `close()` for symmetry with component
  /// lifecycle methods.
  Future<void> dispose() => close();
}
