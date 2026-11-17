// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:dry_devil/integrations/wireless/entities/monitor_mode_lease.dart';

/// Restores a base interface to managed mode.
///
/// [owned] defaults to `false` so a caller can never tear down a monitor it did
/// not create; use [RestoreMonitorModeQuery.fromLease] to restore a lease.
final class RestoreMonitorModeQuery {
  const RestoreMonitorModeQuery({
    required this.baseInterface,
    this.monitorInterface,
    this.owned = false,
  });

  factory RestoreMonitorModeQuery.fromLease(MonitorModeLease lease) {
    return RestoreMonitorModeQuery(
      baseInterface: lease.baseInterface,
      monitorInterface: lease.monitorInterface,
      owned: lease.owned,
    );
  }

  final String baseInterface;
  final String? monitorInterface;
  final bool owned;
}
