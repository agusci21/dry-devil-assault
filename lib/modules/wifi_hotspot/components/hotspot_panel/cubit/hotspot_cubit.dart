import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/wifi_hotspot/components/hotspot_panel/cubit/hotspot_state.dart';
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

/// Coordinates the own WiFi hotspot panel.
///
/// Every mutation is persisted by [IHotspotService]; the cubit only owns the
/// loading/busy guards and maps failures to normalized [AppError]s.
final class HotspotCubit extends Cubit<HotspotState> {
  HotspotCubit({required IHotspotService service})
    : _service = service,
      super(const HotspotState());

  final IHotspotService _service;

  /// Reads the runtime status and the persisted configuration.
  Future<void> load() async {
    if (state.isLoading || state.isBusy) return;
    emit(state.copyWith(isLoading: true, error: null));
    try {
      final output = await _service.readStatus(const ReadHotspotStatusInput());
      switch (output) {
        case ReadHotspotStatusSuccess(:final status):
          emit(state.copyWith(status: status, isLoading: false, saved: false));
        case ReadHotspotStatusFailed(:final error):
          emit(state.copyWith(isLoading: false, error: error));
      }
    } catch (error) {
      emit(state.copyWith(isLoading: false, error: UnexpectedError('$error')));
    }
  }

  /// Starts or stops the hotspot.
  Future<void> toggleEnabled(bool value) async {
    if (state.isBusy || state.isLoading || state.status == null) return;
    await _run(
      () => _service.setEnabled(SetHotspotEnabledInput(value)),
      onSuccess: (output) {
        switch (output) {
          case SetHotspotEnabledSuccess(:final status):
            return state.copyWith(status: status, saved: true);
          case SetHotspotEnabledFailed(:final error):
            return state.copyWith(error: error);
        }
      },
    );
  }

  /// Changes the hidden-SSID flag and keeps the runtime fields intact.
  Future<void> toggleHidden(bool value) async {
    if (state.isBusy || state.isLoading || state.status == null) return;
    await _run(
      () => _service.setHidden(SetHotspotHiddenInput(value)),
      onSuccess: (output) {
        switch (output) {
          case SetHotspotHiddenSuccess(:final config):
            final current = state.status!;
            return state.copyWith(
              status: HotspotStatus(
                running: current.running,
                config: config,
                hasSsh: current.hasSsh,
              ),
              saved: true,
            );
          case SetHotspotHiddenFailed(:final error):
            return state.copyWith(error: error);
        }
      },
    );
  }

  /// Generates fresh credentials and, if needed, restarts the unit.
  Future<void> regenerate() async {
    if (state.isBusy || state.isLoading || state.status == null) return;
    await _run(
      () => _service.regenerateCredentials(const RegenerateCredentialsInput()),
      onSuccess: (output) {
        switch (output) {
          case RegenerateCredentialsSuccess(:final config):
            final current = state.status!;
            return state.copyWith(
              status: HotspotStatus(
                running: current.running,
                config: config,
                hasSsh: current.hasSsh,
              ),
              saved: true,
            );
          case RegenerateCredentialsFailed(:final error):
            return state.copyWith(error: error);
        }
      },
    );
  }

  /// Clears the last error without changing the rest of the state.
  void clearError() {
    if (state.error == null) return;
    emit(state.copyWith(clearError: true));
  }

  Future<void> _run<T>(
    Future<T> Function() action, {
    required HotspotState Function(T output) onSuccess,
  }) async {
    emit(state.copyWith(isBusy: true, error: null, saved: false));
    try {
      final output = await action();
      emit(onSuccess(output).copyWith(isBusy: false));
    } catch (error) {
      emit(state.copyWith(isBusy: false, error: UnexpectedError('$error')));
    }
  }
}
