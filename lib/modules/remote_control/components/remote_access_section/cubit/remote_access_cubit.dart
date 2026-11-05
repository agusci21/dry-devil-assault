import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/integrations/network/i_local_address_source.dart';
import 'package:dry_devil/modules/remote_control/components/remote_access_section/cubit/remote_access_state.dart';
import 'package:dry_devil/modules/remote_control/entities/remote_access_config.dart';
import 'package:dry_devil/modules/remote_control/services/remote_access/i_remote_access_service.dart';
import 'package:dry_devil/modules/remote_control/services/remote_access/input_output/regenerate_token/regenerate_token_input.dart';
import 'package:dry_devil/modules/remote_control/services/remote_access/input_output/regenerate_token/regenerate_token_output.dart';
import 'package:dry_devil/modules/remote_control/services/remote_access_runtime/i_remote_access_runtime.dart';
import 'package:dry_devil/modules/remote_control/services/remote_access_runtime/input_output/apply/apply_remote_access_input.dart';
import 'package:dry_devil/modules/remote_control/services/remote_access_runtime/input_output/status/remote_api_status_input.dart';
import 'package:dry_devil/modules/remote_control/services/remote_access_runtime/input_output/status/remote_api_status_output.dart';

/// Coordinates the remote access section lifecycle.
///
/// Every toggle persists the new configuration and applies it to the listener,
/// so the switch always reflects the real socket state. Regenerating a token
/// re-applies it while the listener is running so the new secret takes effect.
final class RemoteAccessCubit extends Cubit<RemoteAccessState> {
  RemoteAccessCubit({
    required IRemoteAccessRuntime runtime,
    required IRemoteAccessService service,
    required ILocalAddressSource addressSource,
  }) : _runtime = runtime,
       _service = service,
       _addressSource = addressSource,
       super(const RemoteAccessState());

  final IRemoteAccessRuntime _runtime;
  final IRemoteAccessService _service;
  final ILocalAddressSource _addressSource;

  /// Reads the listener status and the persisted configuration.
  Future<void> load() async {
    if (state.isLoading || state.isBusy) return;
    emit(state.copyWith(isLoading: true, error: null));
    try {
      final host = await _resolveHost();
      final output = await _runtime.status(const RemoteApiStatusInput());
      switch (output) {
        case RemoteApiStatusSuccess(:final status):
          emit(
            state.copyWith(
              config: status.config,
              host: host,
              status: status,
              isLoading: false,
              saved: false,
            ),
          );
        case RemoteApiStatusFailed(:final error):
          emit(state.copyWith(host: host, isLoading: false, error: error));
      }
    } catch (error) {
      emit(state.copyWith(isLoading: false, error: UnexpectedError('$error')));
    }
  }

  /// Resolves the advertised host, falling back to the field default.
  Future<String> _resolveHost() async {
    try {
      final address = await _addressSource.primaryAddress();
      return address ?? RemoteAccessState.defaultHost;
    } catch (_) {
      return RemoteAccessState.defaultHost;
    }
  }

  /// Enables/disables the API and applies the change immediately.
  Future<void> toggleEnabled(bool value) async {
    if (state.isBusy || state.isLoading) return;
    await _applyConfig(state.config.copyWith(enabled: value));
  }

  /// Switches between HTTP and HTTPS and applies the change immediately.
  Future<void> toggleHttps(bool value) async {
    if (state.isBusy || state.isLoading) return;
    await _applyConfig(state.config.copyWith(httpsEnabled: value));
  }

  /// Enables/disables bearer authentication and applies the change.
  Future<void> toggleAuth(bool value) async {
    if (state.isBusy || state.isLoading) return;
    await _applyConfig(state.config.copyWith(authEnabled: value));
  }

  /// Persists the current configuration and applies it to the listener.
  Future<void> apply() async {
    if (state.isBusy || state.isLoading) return;
    await _applyConfig(state.config);
  }

  /// Generates and persists a new token.
  ///
  /// When the listener is running it is re-applied with the new token so the
  /// previous secret stops working.
  Future<void> regenerateToken() async {
    if (state.isBusy || state.isLoading) return;
    emit(state.copyWith(isBusy: true, error: null, saved: false));
    try {
      final output = await _service.regenerateToken(
        const RegenerateTokenInput(),
      );
      switch (output) {
        case RegenerateTokenFailed(:final error):
          emit(state.copyWith(isBusy: false, error: error));
          return;
        case RegenerateTokenSuccess(:final config):
          if (!state.isRunning) {
            emit(state.copyWith(config: config, isBusy: false, saved: true));
            return;
          }
          final applied = await _runtime.apply(ApplyRemoteAccessInput(config));
          switch (applied) {
            case RemoteApiStatusSuccess(:final status):
              emit(
                state.copyWith(
                  config: status.config,
                  status: status,
                  isBusy: false,
                  saved: true,
                ),
              );
            case RemoteApiStatusFailed(:final error):
              emit(state.copyWith(config: config, isBusy: false, error: error));
          }
      }
    } catch (error) {
      emit(state.copyWith(isBusy: false, error: UnexpectedError('$error')));
    }
  }

  Future<void> _applyConfig(RemoteAccessConfig config) async {
    emit(
      state.copyWith(config: config, isBusy: true, error: null, saved: false),
    );
    try {
      final output = await _runtime.apply(ApplyRemoteAccessInput(config));
      switch (output) {
        case RemoteApiStatusSuccess(:final status):
          emit(
            state.copyWith(
              config: status.config,
              status: status,
              isBusy: false,
              saved: true,
            ),
          );
        case RemoteApiStatusFailed(:final error):
          emit(state.copyWith(isBusy: false, error: error));
      }
    } catch (error) {
      emit(state.copyWith(isBusy: false, error: UnexpectedError('$error')));
    }
  }
}
