// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:equatable/equatable.dart';

/// Ownership record for a monitor-mode interface created by the app.
///
/// [owned] is only `true` when this manager created [monitorInterface]. A lease
/// with `owned: false` is informational: restore must never tear it down.
final class MonitorModeLease extends Equatable {
  const MonitorModeLease({
    required this.baseInterface,
    required this.monitorInterface,
    required this.owned,
    required this.alreadyMonitor,
    required this.createdAt,
    this.ownerPid,
  });

  /// Original managed interface (for example `wlan0`).
  final String baseInterface;

  /// Interface currently in monitor mode.
  final String monitorInterface;

  /// `true` only when `airmon-ng start` created the monitor in this lease.
  final bool owned;

  /// `true` when the interface (or a monitor) already existed before enabling.
  final bool alreadyMonitor;

  final DateTime createdAt;

  /// PID of the process that created an [owned] lease.
  ///
  /// Leases written by older builds have no `ownerPid` and decode as `null`,
  /// which is treated as orphaned. A live foreign [ownerPid] means another
  /// process (daemon or app) still owns the monitor, so recovery must keep the
  /// lease instead of tearing the interface down.
  final int? ownerPid;

  Map<String, Object?> toJson() => <String, Object?>{
    'baseInterface': baseInterface,
    'monitorInterface': monitorInterface,
    'owned': owned,
    'alreadyMonitor': alreadyMonitor,
    'createdAt': createdAt.toIso8601String(),
    'ownerPid': ownerPid,
  };

  /// Returns `null` for a corrupt or incomplete runtime document.
  static MonitorModeLease? fromJson(Map<String, Object?> json) {
    final base = json['baseInterface'];
    final monitor = json['monitorInterface'];
    final owned = json['owned'];
    final alreadyMonitor = json['alreadyMonitor'];
    final createdAt = json['createdAt'];
    if (base is! String ||
        monitor is! String ||
        owned is! bool ||
        alreadyMonitor is! bool ||
        createdAt is! String) {
      return null;
    }
    final created = DateTime.tryParse(createdAt);
    if (created == null) return null;
    final rawOwnerPid = json['ownerPid'];
    return MonitorModeLease(
      baseInterface: base,
      monitorInterface: monitor,
      owned: owned,
      alreadyMonitor: alreadyMonitor,
      createdAt: created,
      ownerPid: rawOwnerPid is int ? rawOwnerPid : null,
    );
  }

  @override
  List<Object?> get props => [
    baseInterface,
    monitorInterface,
    owned,
    alreadyMonitor,
    createdAt,
    ownerPid,
  ];
}
