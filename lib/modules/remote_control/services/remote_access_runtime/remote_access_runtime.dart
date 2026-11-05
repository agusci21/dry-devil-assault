import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/integrations/security/i_token_generator.dart';
import 'package:dry_devil/integrations/systemd/i_remote_access_daemon.dart';
import 'package:dry_devil/modules/control_api/services/control_http/i_control_http_server.dart';
import 'package:dry_devil/modules/control_api/services/control_http/input_output/start_control_http_input.dart';
import 'package:dry_devil/modules/control_api/services/control_http/input_output/start_control_http_output.dart';
import 'package:dry_devil/modules/remote_control/entities/remote_access_config.dart';
import 'package:dry_devil/modules/remote_control/entities/remote_api_status.dart';
import 'package:dry_devil/modules/remote_control/services/remote_access/i_remote_access_service.dart';
import 'package:dry_devil/modules/remote_control/services/remote_access/input_output/read_remote_access/read_remote_access_input.dart';
import 'package:dry_devil/modules/remote_control/services/remote_access/input_output/read_remote_access/read_remote_access_output.dart';
import 'package:dry_devil/modules/remote_control/services/remote_access/input_output/set_remote_access/set_remote_access_input.dart';
import 'package:dry_devil/modules/remote_control/services/remote_access/input_output/set_remote_access/set_remote_access_output.dart';
import 'package:dry_devil/modules/remote_control/services/remote_access_runtime/i_remote_access_runtime.dart';
import 'package:dry_devil/modules/remote_control/services/remote_access_runtime/input_output/apply/apply_remote_access_input.dart';
import 'package:dry_devil/modules/remote_control/services/remote_access_runtime/input_output/status/remote_api_status_input.dart';
import 'package:dry_devil/modules/remote_control/services/remote_access_runtime/input_output/status/remote_api_status_output.dart';
import 'package:dry_devil/modules/remote_control/services/remote_access_runtime/input_output/stop/stop_remote_access_input.dart';

/// `IRemoteAccessRuntime` implementation.
///
/// Owns the transitions between the persisted [RemoteAccessConfig] and the
/// `IControlHttpServer` listener. Failures are normalized; nothing throws.
final class RemoteAccessRuntime implements IRemoteAccessRuntime {
  RemoteAccessRuntime({
    required IRemoteAccessService remoteAccess,
    required IControlHttpServer server,
    required ITokenGenerator tokenGenerator,
    IRemoteAccessDaemon? daemon,
    this.tlsDirectory = defaultTlsDirectory,
    this.daemonProbeAttempts = defaultDaemonProbeAttempts,
    this.daemonProbeInterval = defaultDaemonProbeInterval,
  }) : _remoteAccess = remoteAccess,
       _server = server,
       _tokenGenerator = tokenGenerator,
       _daemon = daemon;

  /// Default directory holding `cert.pem`/`key.pem` in the field deployment.
  static const String defaultTlsDirectory = '/etc/dry-devil/tls';

  /// How many times the runtime probes the daemon after restarting it.
  ///
  /// `systemctl restart` returns as soon as the process is spawned, not when
  /// it has bound the port, so a short retry window avoids a spurious
  /// in-process fallback.
  static const int defaultDaemonProbeAttempts = 10;

  /// Delay between daemon port probes.
  static const Duration defaultDaemonProbeInterval = Duration(
    milliseconds: 200,
  );

  static const String _bindAddress = '0.0.0.0';

  final IRemoteAccessService _remoteAccess;
  final IControlHttpServer _server;
  final ITokenGenerator _tokenGenerator;

  /// Optional field daemon that owns the WiFi listener when installed.
  final IRemoteAccessDaemon? _daemon;

  /// Directory the TLS provider reads the certificate pair from.
  final String tlsDirectory;

  /// Number of probes used while waiting for the daemon to bind.
  final int daemonProbeAttempts;

  /// Delay between daemon probes.
  final Duration daemonProbeInterval;

  @override
  Future<RemoteApiStatusOutput> status(RemoteApiStatusInput input) async {
    try {
      final read = await _remoteAccess.read(const ReadRemoteAccessInput());
      switch (read) {
        case ReadRemoteAccessSuccess(:final config):
          return RemoteApiStatusSuccess(await _snapshot(config));
        case ReadRemoteAccessFailed(:final error):
          return RemoteApiStatusFailed(error);
      }
    } catch (error) {
      return RemoteApiStatusFailed(UnexpectedError('$error'));
    }
  }

  @override
  Future<RemoteApiStatusOutput> apply(ApplyRemoteAccessInput input) async {
    try {
      if (!input.config.enabled) {
        await _server.stop();
        final persisted = await _remoteAccess.set(
          SetRemoteAccessInput(input.config),
        );
        switch (persisted) {
          case SetRemoteAccessSuccess(:final config):
            await _restartDaemonIfInstalled();
            return RemoteApiStatusSuccess(await _snapshot(config));
          case SetRemoteAccessFailed(:final error):
            return RemoteApiStatusFailed(error);
        }
      }

      var config = input.config;
      if (config.authEnabled && !config.hasToken) {
        config = config.copyWith(token: _tokenGenerator.generate());
      }

      final persisted = await _remoteAccess.set(SetRemoteAccessInput(config));
      switch (persisted) {
        case SetRemoteAccessSuccess(config: final saved):
          config = saved;
        case SetRemoteAccessFailed(:final error):
          return RemoteApiStatusFailed(error);
      }

      final delegated = await _applyThroughDaemon(config);
      if (delegated != null) return delegated;

      if (_server.isRunning) {
        await _server.stop();
      }

      final started = await _server.start(
        StartControlHttpInput(
          port: config.httpsEnabled ? config.httpsPort : config.httpPort,
          useTls: config.httpsEnabled,
          requireAuth: config.authEnabled,
          token: config.token,
          bindAddress: _bindAddress,
          tlsDirectory: tlsDirectory,
        ),
      );
      switch (started) {
        case StartControlHttpSuccess(:final port, :final scheme):
          return RemoteApiStatusSuccess(
            RemoteApiStatus(
              running: true,
              port: port,
              scheme: scheme,
              config: config,
            ),
          );
        case StartControlHttpFailed(:final error):
          return RemoteApiStatusFailed(error);
      }
    } catch (error) {
      return RemoteApiStatusFailed(UnexpectedError('$error'));
    }
  }

  @override
  Future<RemoteApiStatusOutput> stop(StopRemoteAccessInput input) async {
    try {
      await _server.stop();
      final read = await _remoteAccess.read(const ReadRemoteAccessInput());
      switch (read) {
        case ReadRemoteAccessSuccess(:final config):
          await _restartDaemonIfInstalled();
          return RemoteApiStatusSuccess(await _snapshot(config));
        case ReadRemoteAccessFailed(:final error):
          return RemoteApiStatusFailed(error);
      }
    } catch (error) {
      return RemoteApiStatusFailed(UnexpectedError('$error'));
    }
  }

  /// Restarts the daemon when the unit is present, so it re-reads the store.
  Future<void> _restartDaemonIfInstalled() async {
    final daemon = _daemon;
    if (daemon == null) return;
    if (!await daemon.isInstalled()) return;
    await daemon.restart();
  }

  /// Delegates the listener to the daemon.
  ///
  /// Returns `null` when there is no daemon, it is not installed, the restart
  /// fails or the port never starts listening; the caller then binds in-process.
  Future<RemoteApiStatusOutput?> _applyThroughDaemon(
    RemoteAccessConfig config,
  ) async {
    final daemon = _daemon;
    if (daemon == null) return null;
    if (!await daemon.isInstalled()) return null;
    if (_server.isRunning) await _server.stop();
    final restarted = await daemon.restart();
    if (restarted is! Success<void>) return null;
    final port = config.httpsEnabled ? config.httpsPort : config.httpPort;
    for (var attempt = 0; attempt < daemonProbeAttempts; attempt++) {
      if (await daemon.isPortListening(port)) {
        return RemoteApiStatusSuccess(
          RemoteApiStatus(
            running: true,
            port: port,
            scheme: config.httpsEnabled ? 'https' : 'http',
            config: config,
          ),
        );
      }
      if (attempt < daemonProbeAttempts - 1) {
        await Future<void>.delayed(daemonProbeInterval);
      }
    }
    return null;
  }

  Future<RemoteApiStatus> _snapshot(RemoteAccessConfig config) async {
    if (_server.isRunning) {
      return RemoteApiStatus(
        running: true,
        port: _server.port,
        scheme: _server.scheme,
        config: config,
      );
    }
    if (config.enabled) {
      final daemon = _daemon;
      if (daemon != null) {
        final port = config.httpsEnabled ? config.httpsPort : config.httpPort;
        if (await daemon.isPortListening(port)) {
          return RemoteApiStatus(
            running: true,
            port: port,
            scheme: config.httpsEnabled ? 'https' : 'http',
            config: config,
          );
        }
      }
    }
    return RemoteApiStatus(config: config);
  }
}
