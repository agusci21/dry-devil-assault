import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/field_control/components/field_control_section/cubit/field_control_state.dart';
import 'package:dry_devil/modules/field_control/entities/field_service.dart';
import 'package:dry_devil/modules/field_control/entities/field_service_status.dart';
import 'package:dry_devil/modules/field_control/services/field_control/i_field_control_service.dart';
import 'package:dry_devil/modules/field_control/services/field_control/input_output/prepare_field/prepare_field_input.dart';
import 'package:dry_devil/modules/field_control/services/field_control/input_output/prepare_field/prepare_field_output.dart';
import 'package:dry_devil/modules/field_control/services/field_control/input_output/read_status/read_field_status_input.dart';
import 'package:dry_devil/modules/field_control/services/field_control/input_output/read_status/read_field_status_output.dart';
import 'package:dry_devil/modules/field_control/services/field_control/input_output/run_action/run_field_action_input.dart';
import 'package:dry_devil/modules/field_control/services/field_control/input_output/run_action/run_field_action_output.dart';

/// Power actions triggered from the field-control section.
///
/// Both are executed by the `dry-devil-poweroff` script: `poweroff` shuts the
/// device down and `reboot` restarts it.
enum FieldPowerAction { poweroff, reboot }

/// Coordinates reading and changing the field scripts.
///
/// Every operation ends in a state: failures are normalized into
/// [FieldControlState.error] and never propagated as exceptions.
final class FieldControlCubit extends Cubit<FieldControlState> {
  FieldControlCubit({required IFieldControlService service})
    : _service = service,
      super(const FieldControlState());

  /// Services whose status is read by [load], in display order.
  static const List<FieldService> _statusServices = <FieldService>[
    FieldService.bluetooth,
    FieldService.terminal,
    FieldService.control,
    FieldService.kiosk,
    FieldService.pairing,
    FieldService.display,
    FieldService.dataPort,
  ];

  final IFieldControlService _service;

  /// Reads the status of every field service.
  ///
  /// A failed read is remembered as the first error but does not stop the
  /// remaining reads, so the operator still sees the services that answered.
  Future<void> load() async {
    if (state.isLoading) return;

    emit(state.copyWith(isLoading: true, error: null));

    final statuses = <FieldServiceStatus>[];
    AppError? firstError;

    for (final service in _statusServices) {
      try {
        final output = await _service.readStatus(ReadFieldStatusInput(service));
        switch (output) {
          case ReadFieldStatusSuccess(:final status):
            statuses.add(status);
          case ReadFieldStatusFailed(:final error):
            firstError ??= error;
        }
      } catch (error) {
        firstError ??= UnexpectedError('$error');
      }
    }

    emit(
      state.copyWith(statuses: statuses, isLoading: false, error: firstError),
    );
  }

  /// Enables or disables [service] and re-reads the real state.
  ///
  /// Ignored while another request is in flight.
  Future<void> toggle(FieldService service, bool enabled) async {
    if (state.isBusy || state.isLoading) return;

    emit(state.copyWith(isBusy: true, error: null, prepared: false));
    try {
      final output = await _service.runAction(
        RunFieldActionInput(service: service, action: enabled ? 'on' : 'off'),
      );
      switch (output) {
        case RunFieldActionFailed(:final error):
          emit(state.copyWith(isBusy: false, error: error));
        case RunFieldActionSuccess():
          emit(state.copyWith(isBusy: false));
          await load();
      }
    } catch (error) {
      emit(state.copyWith(isBusy: false, error: UnexpectedError('$error')));
    }
  }

  /// Starts a pairing window of [seconds] seconds.
  Future<void> startPairing({int seconds = 120}) async {
    if (state.isBusy || state.isLoading) return;

    emit(state.copyWith(isBusy: true, error: null));
    try {
      final output = await _service.runAction(
        RunFieldActionInput(
          service: FieldService.pairing,
          action: 'on',
          seconds: seconds,
        ),
      );
      switch (output) {
        case RunFieldActionFailed(:final error):
          emit(state.copyWith(isBusy: false, error: error));
        case RunFieldActionSuccess():
          emit(state.copyWith(isBusy: false));
          await load();
      }
    } catch (error) {
      emit(state.copyWith(isBusy: false, error: UnexpectedError('$error')));
    }
  }

  /// Runs the aggregate prepare action and re-reads the service status.
  Future<void> prepare() async {
    if (state.isBusy || state.isLoading) return;

    emit(state.copyWith(isBusy: true, error: null));
    try {
      final output = await _service.prepareField(const PrepareFieldInput());
      switch (output) {
        case PrepareFieldFailed(:final error):
          emit(state.copyWith(isBusy: false, error: error));
        case PrepareFieldSuccess():
          emit(state.copyWith(isBusy: false, prepared: true));
          await load();
      }
    } catch (error) {
      emit(state.copyWith(isBusy: false, error: UnexpectedError('$error')));
    }
  }

  /// Turns the screen mode on or off and re-reads the service status.
  Future<void> setDisplay(bool on) async {
    if (state.isBusy || state.isLoading) return;

    emit(state.copyWith(isBusy: true, error: null, prepared: false));
    try {
      final output = await _service.runAction(
        RunFieldActionInput(
          service: FieldService.display,
          action: on ? 'on' : 'off',
        ),
      );
      switch (output) {
        case RunFieldActionFailed(:final error):
          emit(state.copyWith(isBusy: false, error: error));
        case RunFieldActionSuccess():
          emit(state.copyWith(isBusy: false));
          await load();
      }
    } catch (error) {
      emit(state.copyWith(isBusy: false, error: UnexpectedError('$error')));
    }
  }

  /// Cambia el modo del puerto de datos USB a `gadget` o `host`.
  ///
  /// Cualquier otro valor se ignora sin tocar el servicio. Al terminar
  /// re-lee el estado para reflejar si el cambio requiere reiniciar.
  Future<void> setDataPort(String mode) async {
    if (mode != 'gadget' && mode != 'host') return;
    if (state.isBusy || state.isLoading) return;

    emit(state.copyWith(isBusy: true, error: null, prepared: false));
    try {
      final output = await _service.runAction(
        RunFieldActionInput(service: FieldService.dataPort, action: mode),
      );
      switch (output) {
        case RunFieldActionFailed(:final error):
          emit(state.copyWith(isBusy: false, error: error));
        case RunFieldActionSuccess():
          emit(state.copyWith(isBusy: false));
          await load();
      }
    } catch (error) {
      emit(state.copyWith(isBusy: false, error: UnexpectedError('$error')));
    }
  }

  /// Shuts down or reboots the device.
  ///
  /// The status is not re-read: the device is about to go down and the
  /// operator explicitly confirmed the action.
  Future<void> power(FieldPowerAction action) async {
    if (state.isBusy || state.isLoading) return;

    emit(state.copyWith(isBusy: true, error: null));
    try {
      final output = await _service.runAction(
        RunFieldActionInput(
          service: FieldService.poweroff,
          action: action == FieldPowerAction.poweroff ? 'poweroff' : 'reboot',
        ),
      );
      switch (output) {
        case RunFieldActionFailed(:final error):
          emit(state.copyWith(isBusy: false, error: error));
        case RunFieldActionSuccess():
          emit(state.copyWith(isBusy: false));
      }
    } catch (error) {
      emit(state.copyWith(isBusy: false, error: UnexpectedError('$error')));
    }
  }

  /// Clears the last error without touching the known statuses.
  void clearError() {
    emit(state.copyWith(error: null));
  }
}
