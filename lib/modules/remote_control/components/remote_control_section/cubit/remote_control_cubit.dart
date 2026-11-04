import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/remote_control/components/remote_control_section/cubit/remote_control_state.dart';
import 'package:dry_devil/modules/remote_control/services/bt_shell/i_bt_shell_service.dart';
import 'package:dry_devil/modules/remote_control/services/bt_shell/input_output/read_bt_shell_status/read_bt_shell_status_input.dart';
import 'package:dry_devil/modules/remote_control/services/bt_shell/input_output/read_bt_shell_status/read_bt_shell_status_output.dart';
import 'package:dry_devil/modules/remote_control/services/bt_shell/input_output/set_bt_shell_enabled/set_bt_shell_enabled_input.dart';
import 'package:dry_devil/modules/remote_control/services/bt_shell/input_output/set_bt_shell_enabled/set_bt_shell_enabled_output.dart';

/// Coordinates reading and toggling the Bluetooth shell unit.
///
/// Every operation ends in a state: failures are normalized into
/// [RemoteControlState.error] and never propagated as exceptions.
final class RemoteControlCubit extends Cubit<RemoteControlState> {
  RemoteControlCubit({required IBtShellService service})
    : _service = service,
      super(const RemoteControlState());

  final IBtShellService _service;

  /// Reads the current unit status.
  Future<void> load() async {
    emit(state.copyWith(isLoading: true, error: null));
    try {
      final output = await _service.readStatus(const ReadBtShellStatusInput());
      switch (output) {
        case ReadBtShellStatusSuccess(:final status):
          emit(state.copyWith(status: status, isLoading: false));
        case ReadBtShellStatusFailed(:final error):
          emit(state.copyWith(isLoading: false, error: error));
      }
    } catch (error) {
      emit(state.copyWith(isLoading: false, error: UnexpectedError('$error')));
    }
  }

  /// Enables or disables the unit and re-reads its real state.
  ///
  /// Ignored while another request is in flight or when the unit is not
  /// installed.
  Future<void> toggle(bool value) async {
    if (state.isBusy || !state.isAvailable) return;

    emit(state.copyWith(isBusy: true, error: null));
    try {
      final output = await _service.setEnabled(SetBtShellEnabledInput(value));
      switch (output) {
        case SetBtShellEnabledFailed(:final error):
          emit(state.copyWith(isBusy: false, error: error));
        case SetBtShellEnabledSuccess():
          final read = await _service.readStatus(
            const ReadBtShellStatusInput(),
          );
          switch (read) {
            case ReadBtShellStatusSuccess(:final status):
              emit(state.copyWith(status: status, isBusy: false));
            case ReadBtShellStatusFailed(:final error):
              emit(state.copyWith(isBusy: false, error: error));
          }
      }
    } catch (error) {
      emit(state.copyWith(isBusy: false, error: UnexpectedError('$error')));
    }
  }
}
