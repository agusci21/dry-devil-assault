import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/openvas/components/openvas_settings_section/cubit/open_vas_settings_state.dart';
import 'package:dry_devil/modules/openvas/entities/gvm_server.dart';
import 'package:dry_devil/modules/openvas/entities/openvas_endpoint.dart';
import 'package:dry_devil/modules/openvas/entities/openvas_runtime_snapshot.dart';
import 'package:dry_devil/modules/openvas/services/runtime/i_openvas_runtime_service.dart';

/// Coordinates the OpenVAS section of Settings.
///
/// All service calls are guarded: failures become state values through
/// [AppError.message], never thrown exceptions.
final class OpenVasSettingsCubit extends Cubit<OpenVasSettingsState> {
  OpenVasSettingsCubit({required IOpenVasRuntimeService service})
    : _service = service,
      super(const OpenVasSettingsState.initial());

  final IOpenVasRuntimeService _service;

  bool _initialized = false;

  /// Loads the snapshot once; later calls are ignored.
  Future<void> init() async {
    if (_initialized) return;
    _initialized = true;
    await refresh();
  }

  /// Re-reads the runtime snapshot, keeping the last known one on failure.
  Future<void> refresh() async {
    if (state.isLoading) return;
    emit(state.copyWith(isLoading: true));
    final snapshot = await _loadSnapshot();
    if (isClosed) return;
    emit(
      state.copyWith(isLoading: false, snapshot: snapshot ?? state.snapshot),
    );
  }

  /// Pulls images and starts the project. Does not wait for the NVT feed.
  Future<void> install() {
    return _runCompose(
      run: (onLog) => _service.install(onLog: onLog),
      successMessage: 'OpenVAS instalado. El feed puede tardar 20–45 minutos.',
      resetLog: true,
    );
  }

  /// Starts an already installed project.
  Future<void> start() {
    return _runCompose(
      run: (onLog) => _service.start(onLog: onLog),
      successMessage: 'OpenVAS levantado. El feed puede tardar 20–45 minutos.',
    );
  }

  /// Stops the project containers.
  Future<void> stop() {
    return _runCompose(
      run: (_) => _service.stop(),
      successMessage: 'OpenVAS detenido.',
    );
  }

  /// Discovers bridges reachable from this device.
  Future<void> discover() async {
    if (state.isBusy) return;
    emit(state.copyWith(isBusy: true, error: null, message: null));

    final result = await _guard(() => _service.discover());
    if (isClosed) return;
    final snapshot = await _loadSnapshot();
    if (isClosed) return;

    final error = result.errorOrNull;
    if (error != null) {
      emit(
        state.copyWith(
          isBusy: false,
          snapshot: snapshot ?? state.snapshot,
          error: error.message,
        ),
      );
      return;
    }

    final servers = result.valueOrNull ?? const <GvmServer>[];
    emit(
      state.copyWith(
        isBusy: false,
        snapshot: snapshot ?? state.snapshot,
        servers: servers,
        message: 'Servidores encontrados: ${servers.length}',
      ),
    );
  }

  /// Persists [server] as the selected bridge and refreshes the snapshot.
  Future<void> useServer(GvmServer server) {
    return _saveEndpoint(
      OpenVasEndpoint(host: server.host, port: server.port, mode: server.mode),
      'Servidor OpenVAS seleccionado: ${server.host}:${server.port}',
    );
  }

  /// Persists the loopback bridge (`127.0.0.1:9391`) as the selection.
  Future<void> useLocal() {
    return _saveEndpoint(
      const OpenVasEndpoint.local(),
      'Servidor OpenVAS local seleccionado: '
      '${OpenVasEndpoint.loopbackHost}:${OpenVasEndpoint.defaultPort}',
    );
  }

  /// Clears the persisted endpoint.
  Future<void> clearEndpoint() {
    return _saveEndpoint(null, 'Servidor OpenVAS quitado.');
  }

  @override
  Future<void> close() async {
    _initialized = false;
    await super.close();
  }

  Future<void> _runCompose({
    required Future<Result<void>> Function(void Function(String) onLog) run,
    required String successMessage,
    bool resetLog = false,
  }) async {
    if (state.isBusy) return;

    final previousLog = resetLog
        ? const <String>[]
        : List<String>.unmodifiable(state.logLines);
    final logLines = <String>[...previousLog];

    emit(
      state.copyWith(
        isBusy: true,
        error: null,
        message: null,
        logLines: previousLog,
      ),
    );

    final result = await _guard(
      () => run((line) => _appendLog(logLines, line)),
    );
    if (isClosed) return;
    final snapshot = await _loadSnapshot();
    if (isClosed) return;

    final error = result.errorOrNull;
    emit(
      state.copyWith(
        isBusy: false,
        snapshot: snapshot ?? state.snapshot,
        message: error == null ? successMessage : null,
        error: error?.message,
      ),
    );
  }

  Future<void> _saveEndpoint(
    OpenVasEndpoint? endpoint,
    String successMessage,
  ) async {
    if (state.isBusy) return;
    emit(state.copyWith(isBusy: true, error: null, message: null));

    final result = await _guard(() => _service.selectEndpoint(endpoint));
    if (isClosed) return;
    final snapshot = await _loadSnapshot();
    if (isClosed) return;

    final error = result.errorOrNull;
    emit(
      state.copyWith(
        isBusy: false,
        snapshot: snapshot ?? state.snapshot,
        message: error == null ? successMessage : null,
        error: error?.message,
      ),
    );
  }

  void _appendLog(List<String> buffer, String line) {
    if (isClosed) return;
    buffer.add(line);
    if (buffer.length > OpenVasSettingsState.maxLogLines) {
      buffer.removeRange(0, buffer.length - OpenVasSettingsState.maxLogLines);
    }
    emit(state.copyWith(logLines: List<String>.unmodifiable(buffer)));
  }

  Future<OpenVasRuntimeSnapshot?> _loadSnapshot() async {
    try {
      return await _service.snapshot();
    } catch (_) {
      return state.snapshot;
    }
  }

  Future<Result<T>> _guard<T>(Future<Result<T>> Function() call) async {
    try {
      return await call();
    } catch (error) {
      return Failure<T>(UnexpectedError('$error'));
    }
  }
}
