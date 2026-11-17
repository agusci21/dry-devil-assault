// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';
import 'dart:io';

import 'package:dry_devil/integrations/wireless/entities/monitor_mode_lease.dart';
import 'package:dry_devil/integrations/wireless/i_monitor_mode_lease_store.dart';

/// Runtime lease file shared by the desktop app and the headless daemon.
///
/// Path resolution (first match wins):
/// 1. `DRY_DEVIL_MONITOR_LEASE`: full path to the lease document.
/// 2. `DRY_DEVIL_RUNTIME_DIR`: directory that receives `dry-devil/<file>`.
/// 3. `/run/dry-devil`: stable path shared by the root daemon and the app.
/// 4. `XDG_RUNTIME_DIR/dry-devil`: used only when `/run` is not writable, so a
///    non-root process on a development machine still persists the lease.
/// 5. The system temporary directory as the last safe fallback.
///
/// Both the daemon and the app run as root in production, so they agree on
/// `/run/dry-devil` without relying on `XDG_RUNTIME_DIR` (which differs between
/// a systemd service and a desktop session).
///
/// All operations are best-effort: a missing directory, a corrupt document or
/// an unavailable filesystem degrade to `null`/no-op instead of throwing.
final class RuntimeMonitorModeLeaseStore implements IMonitorModeLeaseStore {
  RuntimeMonitorModeLeaseStore({String? path}) : path = path ?? defaultPath();

  static const String fileName = 'monitor-mode-lease.json';
  static const String directoryName = 'dry-devil';

  /// Full path override for the lease document.
  static const String leasePathEnvironment = 'DRY_DEVIL_MONITOR_LEASE';

  /// Shared runtime directory override (the store appends [directoryName]).
  static const String runtimeDirEnvironment = 'DRY_DEVIL_RUNTIME_DIR';

  /// Stable runtime root shared by the root daemon and the app.
  static const String sharedRuntimeRoot = '/run';

  final String path;

  static String defaultPath() {
    final explicit = _environment(leasePathEnvironment);
    if (explicit != null) return explicit;

    final configured = _environment(runtimeDirEnvironment);
    if (configured != null) return _fileIn(configured);

    for (final root in <String?>[
      sharedRuntimeRoot,
      _environment('XDG_RUNTIME_DIR'),
    ]) {
      if (root == null) continue;
      final directory = _directoryIn(root);
      if (_isWritable(directory)) return _fileIn(root);
    }
    return _fileIn(Directory.systemTemp.path);
  }

  /// Directory holding the lease document inside [root].
  static String _directoryIn(String root) => _join(root, directoryName);

  static String _fileIn(String root) => _join(_directoryIn(root), fileName);

  /// Creates [path] if needed and proves it is writable with a short probe:
  /// an existing directory owned by another user is not enough.
  static bool _isWritable(String path) {
    final directory = Directory(path);
    final probe = File(_join(path, '.writable'));
    try {
      if (!directory.existsSync()) directory.createSync(recursive: true);
      probe.writeAsStringSync('', flush: true);
      probe.deleteSync();
      return true;
    } on FileSystemException {
      return false;
    }
  }

  static String? _environment(String name) {
    final value = Platform.environment[name]?.trim();
    return (value == null || value.isEmpty) ? null : value;
  }

  static String _join(String base, String name) {
    final separator = Platform.pathSeparator;
    return base.endsWith(separator) ? '$base$name' : '$base$separator$name';
  }

  @override
  Future<MonitorModeLease?> read() async {
    try {
      final file = File(path);
      if (!await file.exists()) return null;
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is! Map) return null;
      return MonitorModeLease.fromJson(Map<String, Object?>.from(decoded));
    } catch (_) {
      // A corrupt or unreadable runtime file is equivalent to no lease.
      return null;
    }
  }

  @override
  Future<void> write(MonitorModeLease lease) async {
    try {
      final file = File(path);
      await file.parent.create(recursive: true);
      await file.writeAsString(jsonEncode(lease.toJson()), flush: true);
    } catch (_) {
      // The lease is advisory; a read-only runtime dir must not break capture.
    }
  }

  @override
  Future<void> clear() async {
    try {
      final file = File(path);
      if (await file.exists()) await file.delete();
    } catch (_) {
      // The stale file is harmless: `recoverStaleLease` re-checks the iface.
    }
  }
}
