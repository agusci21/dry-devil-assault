import 'dart:io';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/integrations/process/i_process_runner.dart';
import 'package:dry_devil/integrations/systemd/i_remote_access_daemon.dart';

/// [IRemoteAccessDaemon] over `systemctl` and a loopback socket probe.
///
/// Every operation is best-effort: systemd may be absent (desktop/CI) and the
/// port probe must never crash the caller.
final class RemoteAccessDaemon implements IRemoteAccessDaemon {
  RemoteAccessDaemon({
    required IProcessRunner processRunner,
    Future<bool> Function(int port)? portProbe,
    this.unitName = 'dry-devil-control.service',
  }) : _processRunner = processRunner,
       _portProbe = portProbe;

  /// Default unit shipped by the `.deb` package.
  static const String defaultUnitName = 'dry-devil-control.service';

  /// Error code returned when `systemctl restart` fails.
  static const String restartErrorCode = 'remote_daemon_restart_failed';

  static const String _executable = 'systemctl';
  static const Duration _probeTimeout = Duration(milliseconds: 300);

  final IProcessRunner _processRunner;
  final Future<bool> Function(int port)? _portProbe;
  final String unitName;

  @override
  Future<bool> isInstalled() async {
    try {
      final result = await _processRunner.run(_executable, <String>[
        'show',
        '-p',
        'LoadState',
        '--value',
        unitName,
      ]);
      return result.isSuccess && result.stdoutTrimmed != 'not-found';
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> isActive() async {
    try {
      final result = await _processRunner.run(_executable, <String>[
        'is-active',
        '--quiet',
        unitName,
      ]);
      return result.isSuccess;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<Result<void>> restart() async {
    try {
      final result = await _processRunner.run(_executable, <String>[
        'restart',
        unitName,
      ]);
      if (result.isSuccess) return const Success<void>(null);
      return Failure<void>(
        CouldNotExecute(
          restartErrorCode,
          details: _details(result),
        ),
      );
    } catch (error) {
      return Failure<void>(
        CouldNotExecute(restartErrorCode, details: '$error'),
      );
    }
  }

  @override
  Future<bool> isPortListening(int port) async {
    try {
      final probe = _portProbe;
      if (probe != null) return await probe(port);
      final socket = await Socket.connect(
        InternetAddress.loopbackIPv4,
        port,
        timeout: _probeTimeout,
      );
      socket.destroy();
      return true;
    } catch (_) {
      return false;
    }
  }

  static String _details(CommandResult result) {
    if (result.stderrTrimmed.isEmpty) {
      return 'exit_code=${result.exitCode}';
    }
    return result.stderrTrimmed;
  }
}
