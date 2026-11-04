import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/remote_control/entities/bt_shell_status.dart';
import 'package:dry_devil/modules/remote_control/repositories/bt_shell/i_bt_shell_repository.dart';
import 'package:dry_devil/modules/remote_control/repositories/bt_shell/query/read_bt_shell_status_query.dart';
import 'package:dry_devil/modules/remote_control/repositories/bt_shell/query/set_bt_shell_enabled_query.dart';
import 'package:dry_devil/modules/remote_control/services/bt_shell/bt_shell_service.dart';
import 'package:dry_devil/modules/remote_control/services/bt_shell/input_output/read_bt_shell_status/read_bt_shell_status_input.dart';
import 'package:dry_devil/modules/remote_control/services/bt_shell/input_output/read_bt_shell_status/read_bt_shell_status_output.dart';
import 'package:dry_devil/modules/remote_control/services/bt_shell/input_output/set_bt_shell_enabled/set_bt_shell_enabled_input.dart';
import 'package:dry_devil/modules/remote_control/services/bt_shell/input_output/set_bt_shell_enabled/set_bt_shell_enabled_output.dart';

final class _FakeBtShellRepository implements IBtShellRepository {
  _FakeBtShellRepository({this.statusResult, this.setEnabledResult});

  final Result<BtShellStatus>? statusResult;
  final Result<void>? setEnabledResult;
  ReadBtShellStatusQuery? lastReadQuery;
  SetBtShellEnabledQuery? lastSetQuery;

  @override
  Future<Result<BtShellStatus>> readStatus(ReadBtShellStatusQuery query) async {
    lastReadQuery = query;
    return statusResult!;
  }

  @override
  Future<Result<void>> setEnabled(SetBtShellEnabledQuery query) async {
    lastSetQuery = query;
    return setEnabledResult!;
  }
}

void main() {
  group('BtShellService.readStatus', () {
    test('maps a successful repository Result to the status', () async {
      const status = BtShellStatus(
        isInstalled: true,
        isEnabled: true,
        isActive: true,
      );
      final repository = _FakeBtShellRepository(
        statusResult: const Success(status),
      );
      final service = BtShellService(repository: repository);

      final output = await service.readStatus(const ReadBtShellStatusInput());

      expect(output, isA<ReadBtShellStatusSuccess>());
      expect((output as ReadBtShellStatusSuccess).status, same(status));
      expect(repository.lastReadQuery, isA<ReadBtShellStatusQuery>());
    });

    test('maps a repository Failure to ReadBtShellStatusFailed', () async {
      const error = CouldNotExecute(
        'bt_shell_status_failed',
        details: 'systemctl denied',
      );
      final service = BtShellService(
        repository: _FakeBtShellRepository(statusResult: const Failure(error)),
      );

      final output = await service.readStatus(const ReadBtShellStatusInput());

      expect(output, isA<ReadBtShellStatusFailed>());
      expect((output as ReadBtShellStatusFailed).error, same(error));
    });
  });

  group('BtShellService.setEnabled', () {
    test('enables the unit and forwards enabled: true', () async {
      final repository = _FakeBtShellRepository(
        setEnabledResult: const Success<void>(null),
      );
      final service = BtShellService(repository: repository);

      final output = await service.setEnabled(
        const SetBtShellEnabledInput(true),
      );

      expect(output, isA<SetBtShellEnabledSuccess>());
      expect(repository.lastSetQuery!.enabled, isTrue);
    });

    test('disables the unit and forwards enabled: false', () async {
      final repository = _FakeBtShellRepository(
        setEnabledResult: const Success<void>(null),
      );
      final service = BtShellService(repository: repository);

      final output = await service.setEnabled(
        const SetBtShellEnabledInput(false),
      );

      expect(output, isA<SetBtShellEnabledSuccess>());
      expect(repository.lastSetQuery!.enabled, isFalse);
    });

    test('maps a repository Failure to SetBtShellEnabledFailed', () async {
      const error = CouldNotExecute(
        'bt_shell_toggle_failed',
        details: 'exit 1',
      );
      final service = BtShellService(
        repository: _FakeBtShellRepository(
          setEnabledResult: const Failure(error),
        ),
      );

      final output = await service.setEnabled(
        const SetBtShellEnabledInput(true),
      );

      expect(output, isA<SetBtShellEnabledFailed>());
      expect((output as SetBtShellEnabledFailed).error, same(error));
    });
  });
}
