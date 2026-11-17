// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:io';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/logging/i_app_logger.dart';
import 'package:dry_devil/core/logging/noop_app_logger.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/integrations/process/i_process_runner.dart';
import 'package:dry_devil/integrations/wireless/entities/monitor_mode_lease.dart';
import 'package:dry_devil/integrations/wireless/entities/monitor_restore_result.dart';
import 'package:dry_devil/integrations/wireless/i_monitor_mode_lease_store.dart';
import 'package:dry_devil/integrations/wireless/i_monitor_mode_manager.dart';
import 'package:dry_devil/integrations/wireless/query/enable_monitor_mode_query.dart';
import 'package:dry_devil/integrations/wireless/query/restore_monitor_mode_query.dart';
import 'package:dry_devil/integrations/wireless/runtime_monitor_mode_lease_store.dart';

/// Monitor-mode lifecycle over `iw`, `airmon-ng`, `ip`, `systemctl` and
/// `nmcli`.
///
/// The app runs as root, so commands are invoked directly (never through a
/// shell and never with `sudo`). Every command is an argument vector.
final class MonitorModeManager implements IMonitorModeManager {
  MonitorModeManager({
    required IProcessRunner processRunner,
    IMonitorModeLeaseStore? leaseStore,
    IAppLogger? logger,
    DateTime Function()? clock,
    int Function()? processId,
    bool Function(int pid)? isProcessAlive,
  }) : _processRunner = processRunner,
       _leaseStore = leaseStore ?? RuntimeMonitorModeLeaseStore(),
       _logger = logger ?? const NoopAppLogger(),
       _clock = clock ?? DateTime.now,
       _processId = processId ?? _systemProcessId,
       _isProcessAlive = isProcessAlive ?? _processExists;

  static const String enableFailedCode = 'monitor_mode_enable_failed';
  static const String restoreIncompleteCode = 'monitor_mode_restore_incomplete';
  static const String restoreFailedCode = 'monitor_mode_restore_failed';
  static const String interfaceRequiredCode = 'monitor_mode_interface_required';
  static const String leaseReadFailedCode = 'monitor_mode_lease_read_failed';
  static const String leaseClearFailedCode = 'monitor_mode_lease_clear_failed';
  static const String leaseWriteFailedCode = 'monitor_mode_lease_write_failed';

  final IProcessRunner _processRunner;
  final IMonitorModeLeaseStore _leaseStore;
  final IAppLogger _logger;
  final DateTime Function() _clock;
  final int Function() _processId;
  final bool Function(int pid) _isProcessAlive;

  /// Serializes enable/restore/recover so the boot recovery of a stale lease
  /// and a new DoS run never toggle the same adapter at the same time.
  Future<void> _queue = Future<void>.value();

  @override
  Future<Result<MonitorModeLease>> enable(EnableMonitorModeQuery query) {
    final base = query.interfaceName.trim();
    if (base.isEmpty) {
      return Future<Result<MonitorModeLease>>.value(
        const Failure<MonitorModeLease>(
          InvalidOperation(interfaceRequiredCode),
        ),
      );
    }
    return _serialize(() => _enableInternal(base));
  }

  Future<Result<MonitorModeLease>> _enableInternal(String base) async {
    // Monitor interface created by `airmon-ng start`, once it ran. Only that
    // name may be deleted by a partial rollback: the base interface never is.
    String? rollbackMonitor;
    try {
      // Re-enabling while our own lease is still live must not start airmon-ng
      // again or duplicate the monitor interface.
      final persisted = await _leaseStore.read();
      if (persisted != null &&
          persisted.owned &&
          persisted.baseInterface == base &&
          await _isMonitor(persisted.monitorInterface)) {
        return Success(persisted);
      }

      // Already monitor: nothing was created by this manager, so it must never
      // be restored later.
      if (await _isMonitor(base)) {
        return Success(
          _leaseFor(base, base, owned: false, alreadyMonitor: true),
        );
      }

      // airmon-ng can reuse a monitor left by another process; claiming it
      // would make restore tear down an interface we did not create.
      final existing = await _existingMonitor(base);
      if (existing != null) {
        return Success(
          _leaseFor(base, existing, owned: false, alreadyMonitor: true),
        );
      }

      await _runQuietly('nmcli', <String>['device', 'disconnect', base]);
      await _runQuietly('systemctl', <String>['stop', 'NetworkManager']);
      await _runQuietly('systemctl', <String>['stop', 'wpa_supplicant']);
      await _runQuietly('airmon-ng', const <String>['check', 'kill']);

      final start = await _tryRun('airmon-ng', <String>['start', base]);
      final output = '${start?.stdout ?? ''}\n${start?.stderr ?? ''}';
      final candidate = _parseMonitorName(output) ?? '${base}mon';
      rollbackMonitor = candidate;
      final monitor = await _resolveMonitor(candidate, base);
      if (monitor == null) {
        // Undo every partial change even when airmon-ng already returned
        // success but the monitor is not usable.
        await _restoreLease(
          base: base,
          monitor: candidate,
          clearPersistedLease: false,
        );
        rollbackMonitor = null;
        return Failure<MonitorModeLease>(
          CouldNotExecute(
            enableFailedCode,
            details: _commandDetails(start, output),
          ),
        );
      }
      rollbackMonitor = monitor;

      final lease = _leaseFor(
        base,
        monitor,
        owned: true,
        alreadyMonitor: false,
      );
      if (!await _persistLease(lease)) {
        // Without the persisted lease a crash would leave the adapter in
        // monitor mode with NetworkManager stopped, so this counts as a
        // failed enable and rolls the adapter back.
        await _restoreLease(
          base: base,
          monitor: monitor,
          clearPersistedLease: false,
        );
        rollbackMonitor = null;
        return const Failure<MonitorModeLease>(
          CouldNotExecute(leaseWriteFailedCode),
        );
      }
      return Success(lease);
    } catch (error) {
      // NetworkManager was already asked to stop; never leave the adapter in
      // monitor mode because of an unexpected error.
      final monitor = rollbackMonitor;
      if (monitor != null) {
        await _restoreLease(
          base: base,
          monitor: monitor,
          clearPersistedLease: false,
        );
      }
      return Failure<MonitorModeLease>(
        CouldNotExecute(enableFailedCode, details: '$error'),
      );
    }
  }

  @override
  Future<Result<MonitorRestoreResult>> restore(RestoreMonitorModeQuery query) {
    final base = query.baseInterface.trim();
    if (base.isEmpty) {
      return Future<Result<MonitorRestoreResult>>.value(
        const Failure<MonitorRestoreResult>(
          InvalidOperation(interfaceRequiredCode),
        ),
      );
    }
    if (!query.owned) {
      // Never restore an interface this manager did not create.
      return Future<Result<MonitorRestoreResult>>.value(
        Success(
          MonitorRestoreResult(
            baseInterface: base,
            monitorInterface: query.monitorInterface,
            restored: false,
          ),
        ),
      );
    }
    return _serialize(() => _restoreInternal(base, query));
  }

  Future<Result<MonitorRestoreResult>> _restoreInternal(
    String base,
    RestoreMonitorModeQuery query,
  ) async {
    try {
      var monitor = query.monitorInterface?.trim();
      if (monitor == null || monitor.isEmpty) {
        final persisted = await _leaseStore.read();
        if (persisted != null &&
            persisted.owned &&
            persisted.baseInterface == base) {
          monitor = persisted.monitorInterface;
        }
      }
      final result = await _restoreLease(base: base, monitor: monitor);
      if (result.isComplete) return Success(result);
      return Failure<MonitorRestoreResult>(
        CouldNotExecute(
          restoreIncompleteCode,
          details: result.failures.join('; '),
        ),
      );
    } catch (error) {
      return Failure<MonitorRestoreResult>(
        CouldNotExecute(restoreFailedCode, details: '$error'),
      );
    }
  }

  @override
  Future<Result<MonitorModeLease?>> loadLease() async {
    try {
      return Success<MonitorModeLease?>(await _leaseStore.read());
    } catch (error) {
      return Failure<MonitorModeLease?>(
        CouldNotExecute(leaseReadFailedCode, details: '$error'),
      );
    }
  }

  @override
  Future<Result<void>> clearLease() async {
    try {
      await _leaseStore.clear();
      return const Success<void>(null);
    } catch (error) {
      return Failure<void>(
        CouldNotExecute(leaseClearFailedCode, details: '$error'),
      );
    }
  }

  @override
  Future<Result<MonitorRestoreResult?>> recoverStaleLease() {
    return _serialize(_recoverInternal);
  }

  Future<Result<MonitorRestoreResult?>> _recoverInternal() async {
    try {
      final lease = await _leaseStore.read();
      if (lease == null) return const Success<MonitorRestoreResult?>(null);
      if (!lease.owned) {
        await _leaseStore.clear();
        return const Success<MonitorRestoreResult?>(null);
      }

      final ownerPid = lease.ownerPid;
      if (ownerPid != null &&
          ownerPid != _processId() &&
          _isProcessAlive(ownerPid)) {
        // Another live process (daemon or kiosk app) still owns the monitor.
        // Keeping the lease avoids tearing down an in-progress wireless run.
        _logger.info(
          'monitor_mode_lease_foreign_owner',
          'El modo monitor pertenece a otro proceso activo; se conserva el '
              'lease.',
          data: <String, Object?>{'ownerPid': ownerPid},
        );
        return const Success<MonitorRestoreResult?>(null);
      }

      final base = lease.baseInterface.trim();
      final monitor = lease.monitorInterface.trim();
      if (base.isEmpty || monitor.isEmpty) {
        // A corrupt lease cannot be restored; dropping it is the only safe
        // outcome (restoring would target an unnamed interface).
        await _leaseStore.clear();
        return const Success<MonitorRestoreResult?>(null);
      }

      final result = await _restoreInternal(
        base,
        RestoreMonitorModeQuery.fromLease(lease),
      );
      if (result.isFailure) {
        return Failure<MonitorRestoreResult?>(result.errorOrNull!);
      }
      return Success<MonitorRestoreResult?>(result.valueOrNull);
    } catch (error) {
      return Failure<MonitorRestoreResult?>(
        CouldNotExecute(restoreFailedCode, details: '$error'),
      );
    }
  }

  /// Runs [action] after the previous operation, so boot recovery and an
  /// explicit enable/restore never interleave on the same adapter.
  Future<Result<T>> _serialize<T>(Future<Result<T>> Function() action) {
    final result = _queue.then((_) => action());
    _queue = result.then<void>((_) {}, onError: (Object _) {});
    return result;
  }

  /// Writes the lease and verifies it can be read back.
  ///
  /// [IMonitorModeLeaseStore] implementations degrade silently, so without the
  /// read-back a read-only runtime directory would look like a successful
  /// enable and a crash would leave the adapter in monitor mode.
  Future<bool> _persistLease(MonitorModeLease lease) async {
    try {
      await _leaseStore.write(lease);
      return await _leaseStore.read() == lease;
    } on Object {
      return false;
    }
  }

  /// Runs every restoration step even after a failure and aggregates the
  /// failed commands in [MonitorRestoreResult.failures].
  Future<MonitorRestoreResult> _restoreLease({
    required String base,
    String? monitor,
    bool clearPersistedLease = true,
  }) async {
    final failures = <String>[];
    final monitorName = monitor?.trim();

    if (monitorName != null && monitorName.isNotEmpty) {
      // Cleanup of the monitor interface is expected to fail when airmon-ng
      // already removed it, so it is not reported as a restore failure.
      await _runQuietly('airmon-ng', <String>['stop', monitorName]);
      await _runQuietly('iw', <String>['dev', monitorName, 'del']);
    }

    await _runChecked(
      'ip',
      <String>['link', 'set', base, 'down'],
      'ip_link_down',
      failures,
    );
    await _runChecked(
      'iw',
      <String>['dev', base, 'set', 'type', 'managed'],
      'iw_set_managed',
      failures,
    );
    await _runChecked(
      'ip',
      <String>['link', 'set', base, 'up'],
      'ip_link_up',
      failures,
    );
    await _runChecked(
      'systemctl',
      <String>['start', 'NetworkManager'],
      'start_network_manager',
      failures,
    );
    await _runChecked(
      'systemctl',
      <String>['start', 'wpa_supplicant'],
      'start_wpa_supplicant',
      failures,
    );
    await _runChecked(
      'systemctl',
      <String>['start', 'avahi-daemon'],
      'start_avahi_daemon',
      failures,
    );
    await _runChecked(
      'nmcli',
      <String>['device', 'set', base, 'managed', 'yes'],
      'nmcli_set_managed',
      failures,
    );
    await _runChecked(
      'nmcli',
      <String>['device', 'connect', base],
      'nmcli_connect',
      failures,
    );

    if (clearPersistedLease) {
      if (failures.isEmpty) {
        await _leaseStore.clear();
      } else {
        // Keep the lease so the next boot / `recoverStaleLease` retries the
        // restore instead of forgetting an interface still in monitor mode.
        _logger.warning(
          'monitor_mode_lease_kept',
          'La restauración del modo monitor quedó incompleta; se conserva el '
              'lease para reintentar.',
          data: <String, Object?>{
            'baseInterface': base,
            'monitorInterface': monitorName,
            'failures': failures.join('; '),
          },
        );
      }
    }

    return MonitorRestoreResult(
      baseInterface: base,
      monitorInterface: monitorName,
      restored: true,
      failures: failures,
    );
  }

  Future<void> _runChecked(
    String executable,
    List<String> arguments,
    String step,
    List<String> failures,
  ) async {
    final result = await _tryRun(executable, arguments);
    if (result == null) {
      failures.add('$step: process_error');
      return;
    }
    if (result.isSuccess) return;
    final detail = result.stderrTrimmed.isEmpty
        ? 'exit_code=${result.exitCode}'
        : result.stderrTrimmed;
    failures.add('$step: ${_truncate(detail)}');
  }

  Future<void> _runQuietly(String executable, List<String> arguments) async {
    await _tryRun(executable, arguments);
  }

  Future<CommandResult?> _tryRun(
    String executable,
    List<String> arguments,
  ) async {
    try {
      return await _processRunner.run(executable, arguments);
    } catch (_) {
      return null;
    }
  }

  Future<bool> _isMonitor(String interfaceName) async {
    return await _interfaceType(interfaceName) == 'monitor';
  }

  Future<String?> _interfaceType(String interfaceName) async {
    final info = await _tryRun('iw', <String>['dev', interfaceName, 'info']);
    if (info != null && info.isSuccess) {
      final match = RegExp(
        r'^\s*type\s+(\S+)\s*$',
        multiLine: true,
      ).firstMatch(info.stdout);
      final type = match?.group(1);
      if (type != null) return type.toLowerCase();
    }

    final list = await _tryRun('iw', const <String>['dev']);
    if (list == null || !list.isSuccess) return null;
    return _typeFromDeviceList(list.stdout, interfaceName);
  }

  String? _typeFromDeviceList(String output, String interfaceName) {
    String? current;
    for (final line in output.split('\n')) {
      final interface = RegExp(r'^\s*Interface\s+(\S+)\s*$').firstMatch(line);
      if (interface != null) {
        current = interface.group(1);
        continue;
      }
      final type = RegExp(r'^\s*type\s+(\S+)\s*$').firstMatch(line);
      if (type != null && current == interfaceName) {
        return type.group(1)?.toLowerCase();
      }
    }
    return null;
  }

  Future<String?> _existingMonitor(String base) async {
    final fallback = '${base}mon';
    return await _isMonitor(fallback) ? fallback : null;
  }

  Future<String?> _resolveMonitor(String candidate, String base) async {
    final fallback = '${base}mon';
    final names = <String>[candidate, if (candidate != fallback) fallback];
    for (final name in names) {
      if (await _isMonitor(name)) return name;
    }
    return null;
  }

  String? _parseMonitorName(String output) {
    const patterns = <String>[
      r'on\s+\[phy\d+\]([A-Za-z0-9_.-]+)',
      r'monitor mode vif enabled.*?\[phy\d+\]([A-Za-z0-9_.-]+)',
      r'monitor mode enabled on\s+([A-Za-z0-9_.-]+)',
    ];
    for (final pattern in patterns) {
      final match = RegExp(pattern).firstMatch(output);
      final name = match?.group(1);
      if (name != null && name.isNotEmpty) return name;
    }
    return null;
  }

  MonitorModeLease _leaseFor(
    String base,
    String monitor, {
    required bool owned,
    required bool alreadyMonitor,
  }) {
    return MonitorModeLease(
      baseInterface: base,
      monitorInterface: monitor,
      owned: owned,
      alreadyMonitor: alreadyMonitor,
      createdAt: _clock().toUtc(),
      ownerPid: owned ? _processId() : null,
    );
  }

  static int _systemProcessId() => pid;

  /// Liveness source for a persisted lease: the target is Linux, so
  /// `/proc/<pid>` avoids new dependencies. A missing entry means the owner
  /// died and the lease is safe to restore.
  static bool _processExists(int processId) {
    if (processId <= 0) return false;
    try {
      return File('/proc/$processId').existsSync();
    } on FileSystemException {
      return false;
    }
  }

  String _commandDetails(CommandResult? result, String output) {
    if (result == null) {
      return 'airmon-ng start could not be executed';
    }
    final detail = result.stderrTrimmed.isNotEmpty
        ? result.stderrTrimmed
        : result.stdoutTrimmed.isNotEmpty
        ? result.stdoutTrimmed
        : output;
    final clean = _truncate(detail);
    return clean.isEmpty ? 'exit_code=${result.exitCode}' : clean;
  }

  String _truncate(String value, [int maxLength = 300]) {
    final clean = value.replaceAll(RegExp(r'\s+'), ' ').trim();
    return clean.length <= maxLength
        ? clean
        : '${clean.substring(0, maxLength)}…';
  }
}
