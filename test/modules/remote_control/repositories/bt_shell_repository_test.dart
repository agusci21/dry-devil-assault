import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/integrations/process/i_process_runner.dart';
import 'package:dry_devil/modules/remote_control/entities/bt_shell_status.dart';
import 'package:dry_devil/modules/remote_control/repositories/bt_shell/bt_shell_repository.dart';
import 'package:dry_devil/modules/remote_control/repositories/bt_shell/query/read_bt_shell_status_query.dart';
import 'package:dry_devil/modules/remote_control/repositories/bt_shell/query/set_bt_shell_enabled_query.dart';

/// Builds the stdout emitted by `systemctl show` for the three properties.
String _show(String load, String active, String unit) =>
    'LoadState=$load\nActiveState=$active\nUnitFileState=$unit\n';

final class _FakeProcessRunner implements IProcessRunner {
  _FakeProcessRunner({this.result, this.error});

  CommandResult? result;
  Object? error;
  int runCalls = 0;
  String? executable;
  List<String>? arguments;

  @override
  Future<CommandResult> run(String executable, List<String> arguments) async {
    runCalls++;
    this.executable = executable;
    this.arguments = List<String>.from(arguments);
    if (error != null) {
      throw error!;
    }
    return result ?? const CommandResult(exitCode: 0, stdout: '', stderr: '');
  }

  @override
  Future<IProcessHandle> start(String executable, List<String> arguments) =>
      throw UnimplementedError();
}

void main() {
  group('BtShellStatus', () {
    test('derives isRunning from isActive and compares by value', () {
      const status = BtShellStatus(
        isInstalled: true,
        isEnabled: true,
        isActive: true,
      );
      const same = BtShellStatus(
        isInstalled: true,
        isEnabled: true,
        isActive: true,
      );

      expect(status.isRunning, isTrue);
      expect(status, same);
      expect(status.hashCode, same.hashCode);
      expect(BtShellStatus.unitName, 'dry-devil-btshell.service');
    });

    test('isRunning is false when the unit is inactive', () {
      const status = BtShellStatus(
        isInstalled: true,
        isEnabled: false,
        isActive: false,
      );

      expect(status.isRunning, isFalse);
    });
  });

  group('BtShellRepository.readStatus', () {
    test('reads an installed, enabled and active unit', () async {
      final runner = _FakeProcessRunner(
        result: CommandResult(
          exitCode: 0,
          stdout: _show('loaded', 'active', 'enabled'),
          stderr: '',
        ),
      );
      final repository = BtShellRepository(processRunner: runner);

      final result = await repository.readStatus(
        const ReadBtShellStatusQuery(),
      );

      expect(result.isSuccess, isTrue);
      final status = result.valueOrNull!;
      expect(status.isInstalled, isTrue);
      expect(status.isEnabled, isTrue);
      expect(status.isActive, isTrue);
      expect(status.isRunning, isTrue);
      expect(runner.runCalls, 1);
      expect(runner.executable, 'systemctl');
      expect(runner.arguments, <String>[
        'show',
        '-p',
        'LoadState',
        '-p',
        'ActiveState',
        '-p',
        'UnitFileState',
        'dry-devil-btshell.service',
      ]);
    });

    test('reads an installed but inactive and disabled unit', () async {
      final runner = _FakeProcessRunner(
        result: CommandResult(
          exitCode: 0,
          stdout: _show('loaded', 'inactive', 'static'),
          stderr: '',
        ),
      );
      final repository = BtShellRepository(processRunner: runner);

      final result = await repository.readStatus(
        const ReadBtShellStatusQuery(),
      );

      final status = result.valueOrNull!;
      expect(status.isInstalled, isTrue);
      expect(status.isEnabled, isFalse);
      expect(status.isActive, isFalse);
      expect(status.isRunning, isFalse);
    });

    test('treats a not-found unit as not installed, without failing', () async {
      final runner = _FakeProcessRunner(
        result: CommandResult(
          exitCode: 0,
          stdout: _show('not-found', 'inactive', ''),
          stderr: '',
        ),
      );
      final repository = BtShellRepository(processRunner: runner);

      final result = await repository.readStatus(
        const ReadBtShellStatusQuery(),
      );

      expect(result.isSuccess, isTrue);
      final status = result.valueOrNull!;
      expect(status.isInstalled, isFalse);
      expect(status.isEnabled, isFalse);
      expect(status.isActive, isFalse);
    });

    test('fails with stderr details when systemctl exits non-zero', () async {
      final runner = _FakeProcessRunner(
        result: const CommandResult(
          exitCode: 1,
          stdout: '',
          stderr: 'No such unit\n',
        ),
      );
      final repository = BtShellRepository(processRunner: runner);

      final result = await repository.readStatus(
        const ReadBtShellStatusQuery(),
      );

      expect(result.isFailure, isTrue);
      final error = result.errorOrNull;
      expect(error, isA<CouldNotExecute>());
      expect(error!.code, 'bt_shell_status_failed');
      expect((error as CouldNotExecute).details, 'No such unit');
    });

    test('falls back to the exit code when stderr is empty', () async {
      final runner = _FakeProcessRunner(
        result: const CommandResult(exitCode: 3, stdout: '', stderr: '  '),
      );
      final repository = BtShellRepository(processRunner: runner);

      final result = await repository.readStatus(
        const ReadBtShellStatusQuery(),
      );

      final error = result.errorOrNull! as CouldNotExecute;
      expect(error.details, 'exit_code=3');
    });

    test('normalizes a thrown runner exception', () async {
      final runner = _FakeProcessRunner(error: StateError('boom'));
      final repository = BtShellRepository(processRunner: runner);

      final result = await repository.readStatus(
        const ReadBtShellStatusQuery(),
      );

      expect(result.isFailure, isTrue);
      final error = result.errorOrNull;
      expect(error, isA<CouldNotExecute>());
      expect(error!.code, 'bt_shell_status_failed');
      expect((error as CouldNotExecute).details, contains('boom'));
    });
  });

  group('BtShellRepository.setEnabled', () {
    test('runs systemctl enable --now for enabled', () async {
      final runner = _FakeProcessRunner();
      final repository = BtShellRepository(processRunner: runner);

      final result = await repository.setEnabled(
        const SetBtShellEnabledQuery(true),
      );

      expect(result.isSuccess, isTrue);
      expect(runner.runCalls, 1);
      expect(runner.executable, 'systemctl');
      expect(runner.arguments, <String>[
        'enable',
        '--now',
        'dry-devil-btshell.service',
      ]);
    });

    test('runs systemctl disable --now for disabled', () async {
      final runner = _FakeProcessRunner();
      final repository = BtShellRepository(processRunner: runner);

      final result = await repository.setEnabled(
        const SetBtShellEnabledQuery(false),
      );

      expect(result.isSuccess, isTrue);
      expect(runner.executable, 'systemctl');
      expect(runner.arguments, <String>[
        'disable',
        '--now',
        'dry-devil-btshell.service',
      ]);
    });

    test('fails with stderr details when the toggle fails', () async {
      final runner = _FakeProcessRunner(
        result: const CommandResult(
          exitCode: 1,
          stdout: '',
          stderr: 'Access denied\n',
        ),
      );
      final repository = BtShellRepository(processRunner: runner);

      final result = await repository.setEnabled(
        const SetBtShellEnabledQuery(true),
      );

      expect(result.isFailure, isTrue);
      final error = result.errorOrNull;
      expect(error, isA<CouldNotExecute>());
      expect(error!.code, 'bt_shell_toggle_failed');
      expect((error as CouldNotExecute).details, 'Access denied');
    });

    test('falls back to the exit code when stderr is empty', () async {
      final runner = _FakeProcessRunner(
        result: const CommandResult(exitCode: 5, stdout: '', stderr: ''),
      );
      final repository = BtShellRepository(processRunner: runner);

      final result = await repository.setEnabled(
        const SetBtShellEnabledQuery(false),
      );

      final error = result.errorOrNull! as CouldNotExecute;
      expect(error.details, 'exit_code=5');
    });

    test('normalizes a thrown runner exception', () async {
      final runner = _FakeProcessRunner(error: StateError('boom'));
      final repository = BtShellRepository(processRunner: runner);

      final result = await repository.setEnabled(
        const SetBtShellEnabledQuery(true),
      );

      expect(result.isFailure, isTrue);
      final error = result.errorOrNull;
      expect(error, isA<CouldNotExecute>());
      expect(error!.code, 'bt_shell_toggle_failed');
      expect((error as CouldNotExecute).details, contains('boom'));
    });
  });
}
