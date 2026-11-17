// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:dry_devil/integrations/wireless/entities/monitor_mode_lease.dart';

/// Ephemeral lease persistence used to recover a monitor interface after an
/// abrupt app exit.
///
/// This is runtime state, not user configuration: it does not use Hive and it
/// is safe to lose. Implementations must never throw for missing/corrupt files.
abstract interface class IMonitorModeLeaseStore {
  Future<MonitorModeLease?> read();

  Future<void> write(MonitorModeLease lease);

  Future<void> clear();
}
