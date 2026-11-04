import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/remote_control/entities/bt_shell_status.dart';
import 'package:dry_devil/modules/remote_control/repositories/bt_shell/query/read_bt_shell_status_query.dart';
import 'package:dry_devil/modules/remote_control/repositories/bt_shell/query/set_bt_shell_enabled_query.dart';

/// Domain contract to inspect and toggle the Bluetooth shell unit.
abstract interface class IBtShellRepository {
  /// Reads installation, boot and runtime state of the unit.
  Future<Result<BtShellStatus>> readStatus(ReadBtShellStatusQuery query);

  /// Enables (`--now`) or disables (`--now`) the unit.
  Future<Result<void>> setEnabled(SetBtShellEnabledQuery query);
}
