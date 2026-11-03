import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/integrations/process/i_process_runner.dart';
import 'package:dry_devil/modules/power/entities/power_action.dart';
import 'package:dry_devil/modules/power/repositories/power/i_power_repository.dart';
import 'package:dry_devil/modules/power/repositories/power/query/power_action_query.dart';

/// `IPowerRepository` over [IProcessRunner] and `systemctl`.
final class PowerRepository implements IPowerRepository {
  PowerRepository({required IProcessRunner processRunner})
    : _processRunner = processRunner;

  static const String errorCode = 'power_action_failed';

  final IProcessRunner _processRunner;

  @override
  Future<Result<void>> run(PowerActionQuery query) async {
    final arguments = switch (query.action) {
      PowerAction.shutdown => const <String>['poweroff'],
      PowerAction.reboot => const <String>['reboot'],
      PowerAction.restartApp => const <String>['restart', 'dry_devil.service'],
    };

    try {
      final result = await _processRunner.run('systemctl', arguments);
      if (!result.isSuccess) {
        final details = result.stderrTrimmed.isEmpty
            ? 'exit_code=${result.exitCode}'
            : result.stderrTrimmed;
        return Failure<void>(CouldNotExecute(errorCode, details: details));
      }
      return const Success<void>(null);
    } catch (error) {
      return Failure<void>(CouldNotExecute(errorCode, details: '$error'));
    }
  }
}
