import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/integrations/process/i_process_runner.dart';
import 'package:dry_devil/modules/remote_control/entities/bt_shell_status.dart';
import 'package:dry_devil/modules/remote_control/repositories/bt_shell/i_bt_shell_repository.dart';
import 'package:dry_devil/modules/remote_control/repositories/bt_shell/query/read_bt_shell_status_query.dart';
import 'package:dry_devil/modules/remote_control/repositories/bt_shell/query/set_bt_shell_enabled_query.dart';

/// `IBtShellRepository` over [IProcessRunner] and `systemctl`.
final class BtShellRepository implements IBtShellRepository {
  BtShellRepository({required IProcessRunner processRunner})
    : _processRunner = processRunner;

  static const String executable = 'systemctl';
  static const String readErrorCode = 'bt_shell_status_failed';
  static const String toggleErrorCode = 'bt_shell_toggle_failed';

  static const List<String> _readArguments = <String>[
    'show',
    '-p',
    'LoadState',
    '-p',
    'ActiveState',
    '-p',
    'UnitFileState',
    BtShellStatus.unitName,
  ];

  final IProcessRunner _processRunner;

  @override
  Future<Result<BtShellStatus>> readStatus(
    ReadBtShellStatusQuery query,
  ) async {
    try {
      final result = await _processRunner.run(executable, _readArguments);
      if (!result.isSuccess) {
        return Failure<BtShellStatus>(
          CouldNotExecute(readErrorCode, details: _details(result)),
        );
      }

      final values = _parseProperties(result.stdout);
      final loadState = values['LoadState'];
      if (loadState == 'not-found') {
        return const Success<BtShellStatus>(
          BtShellStatus(isInstalled: false, isEnabled: false, isActive: false),
        );
      }

      return Success<BtShellStatus>(
        BtShellStatus(
          isInstalled: true,
          isEnabled: values['UnitFileState'] == 'enabled',
          isActive: values['ActiveState'] == 'active',
        ),
      );
    } catch (error) {
      return Failure<BtShellStatus>(
        CouldNotExecute(readErrorCode, details: '$error'),
      );
    }
  }

  @override
  Future<Result<void>> setEnabled(SetBtShellEnabledQuery query) async {
    final arguments = <String>[
      query.enabled ? 'enable' : 'disable',
      '--now',
      BtShellStatus.unitName,
    ];

    try {
      final result = await _processRunner.run(executable, arguments);
      if (!result.isSuccess) {
        return Failure<void>(
          CouldNotExecute(toggleErrorCode, details: _details(result)),
        );
      }
      return const Success<void>(null);
    } catch (error) {
      return Failure<void>(
        CouldNotExecute(toggleErrorCode, details: '$error'),
      );
    }
  }

  /// Parses `Clave=Valor` lines, ignoring blank and malformed ones.
  static Map<String, String> _parseProperties(String stdout) {
    final values = <String, String>{};
    for (final rawLine in stdout.split('\n')) {
      final line = rawLine.trim();
      final separator = line.indexOf('=');
      if (separator <= 0) {
        continue;
      }
      values[line.substring(0, separator)] = line.substring(separator + 1);
    }
    return values;
  }

  /// Error detail: trimmed stderr when present, otherwise the exit code.
  static String _details(CommandResult result) {
    if (result.stderrTrimmed.isEmpty) {
      return 'exit_code=${result.exitCode}';
    }
    return result.stderrTrimmed;
  }
}
