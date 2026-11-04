import 'package:dry_devil/modules/remote_control/repositories/bt_shell/i_bt_shell_repository.dart';
import 'package:dry_devil/modules/remote_control/repositories/bt_shell/query/read_bt_shell_status_query.dart';
import 'package:dry_devil/modules/remote_control/repositories/bt_shell/query/set_bt_shell_enabled_query.dart';
import 'package:dry_devil/modules/remote_control/services/bt_shell/i_bt_shell_service.dart';
import 'package:dry_devil/modules/remote_control/services/bt_shell/input_output/read_bt_shell_status/read_bt_shell_status_input.dart';
import 'package:dry_devil/modules/remote_control/services/bt_shell/input_output/read_bt_shell_status/read_bt_shell_status_output.dart';
import 'package:dry_devil/modules/remote_control/services/bt_shell/input_output/set_bt_shell_enabled/set_bt_shell_enabled_input.dart';
import 'package:dry_devil/modules/remote_control/services/bt_shell/input_output/set_bt_shell_enabled/set_bt_shell_enabled_output.dart';

/// `IBtShellService` implementation.
///
/// Delegates to [IBtShellRepository] and translates its `Result` into the
/// typed service output. No business rules live here.
final class BtShellService implements IBtShellService {
  BtShellService({required IBtShellRepository repository})
    : _repository = repository;

  final IBtShellRepository _repository;

  @override
  Future<ReadBtShellStatusOutput> readStatus(
    ReadBtShellStatusInput input,
  ) async {
    final result = await _repository.readStatus(const ReadBtShellStatusQuery());
    return result.fold(
      onSuccess: ReadBtShellStatusSuccess.new,
      onFailure: ReadBtShellStatusFailed.new,
    );
  }

  @override
  Future<SetBtShellEnabledOutput> setEnabled(
    SetBtShellEnabledInput input,
  ) async {
    final result = await _repository.setEnabled(
      SetBtShellEnabledQuery(input.enabled),
    );
    return result.fold(
      onSuccess: (_) => const SetBtShellEnabledSuccess(),
      onFailure: SetBtShellEnabledFailed.new,
    );
  }
}
