import 'package:dry_devil/modules/remote_control/services/bt_shell/input_output/read_bt_shell_status/read_bt_shell_status_input.dart';
import 'package:dry_devil/modules/remote_control/services/bt_shell/input_output/read_bt_shell_status/read_bt_shell_status_output.dart';
import 'package:dry_devil/modules/remote_control/services/bt_shell/input_output/set_bt_shell_enabled/set_bt_shell_enabled_input.dart';
import 'package:dry_devil/modules/remote_control/services/bt_shell/input_output/set_bt_shell_enabled/set_bt_shell_enabled_output.dart';

/// Casos de uso del shell Bluetooth que consume el cubit de control remoto.
abstract interface class IBtShellService {
  Future<ReadBtShellStatusOutput> readStatus(ReadBtShellStatusInput input);

  Future<SetBtShellEnabledOutput> setEnabled(SetBtShellEnabledInput input);
}
