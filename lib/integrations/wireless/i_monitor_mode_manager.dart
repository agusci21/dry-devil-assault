// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/integrations/wireless/entities/monitor_mode_lease.dart';
import 'package:dry_devil/integrations/wireless/entities/monitor_restore_result.dart';
import 'package:dry_devil/integrations/wireless/query/enable_monitor_mode_query.dart';
import 'package:dry_devil/integrations/wireless/query/restore_monitor_mode_query.dart';

/// Reusable monitor-mode lifecycle shared by every wireless feature.
///
/// [enable] is idempotent and records an [MonitorModeLease] only when it created
/// the monitor interface. [restore] only tears down leases marked `owned` and
/// runs every step best-effort, aggregating command failures.
abstract interface class IMonitorModeManager {
  Future<Result<MonitorModeLease>> enable(EnableMonitorModeQuery query);

  Future<Result<MonitorRestoreResult>> restore(RestoreMonitorModeQuery query);

  /// Reads the lease persisted for crash recovery. Never restores by itself.
  Future<Result<MonitorModeLease?>> loadLease();

  Future<Result<void>> clearLease();

  /// Explicit recovery entry point for the next app start (or a manual UI
  /// action). It only acts on an owned lease; stale/corrupt state is cleared.
  Future<Result<MonitorRestoreResult?>> recoverStaleLease();
}
