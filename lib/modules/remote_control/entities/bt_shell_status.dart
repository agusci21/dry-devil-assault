import 'package:equatable/equatable.dart';

/// Immutable snapshot of the Bluetooth shell systemd unit.
///
/// Mirrors what `systemctl show` reports for the unit, so the UI and the
/// service layer can decide whether the terminal is available and running.
final class BtShellStatus extends Equatable {
  const BtShellStatus({
    required this.isInstalled,
    required this.isEnabled,
    required this.isActive,
  });

  /// Unit name installed and managed by the package.
  static const String unitName = 'dry-devil-btshell.service';

  /// The unit file exists (`LoadState` is not `not-found`).
  final bool isInstalled;

  /// The unit is enabled at boot (`UnitFileState=enabled`).
  final bool isEnabled;

  /// The unit is currently active (`ActiveState=active`).
  final bool isActive;

  /// The Bluetooth shell is accepting connections.
  bool get isRunning => isActive;

  @override
  List<Object?> get props => [isInstalled, isEnabled, isActive];
}
