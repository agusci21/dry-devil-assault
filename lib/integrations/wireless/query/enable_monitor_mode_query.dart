// SPDX-License-Identifier: AGPL-3.0-or-later

/// Puts [interfaceName] into monitor mode, creating a lease when this manager
/// had to create the monitor interface.
final class EnableMonitorModeQuery {
  const EnableMonitorModeQuery({required this.interfaceName});

  final String interfaceName;
}
