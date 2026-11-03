import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/integrations/app_shutdown/i_app_shutdown_coordinator.dart';
import 'package:dry_devil/modules/power/entities/power_action.dart';
import 'package:dry_devil/modules/power/repositories/power/i_power_repository.dart';
import 'package:dry_devil/modules/power/repositories/power/query/power_action_query.dart';
import 'package:dry_devil/modules/power/services/power/i_power_service.dart';
import 'package:dry_devil/modules/power/services/power/input_output/run_power_action/run_power_action_input.dart';
import 'package:dry_devil/modules/power/services/power/input_output/run_power_action/run_power_action_output.dart';

/// `IPowerService` implementation.
///
/// For [PowerAction.shutdown] and [PowerAction.reboot] it flushes logs and
/// stops long-lived resources through the shutdown coordinator before handing
/// the host to `systemctl`.
///
/// [PowerAction.restartApp] intentionally skips the coordinator: `systemd`
/// stops and starts the unit, and the unit's `ExecStop` already cleans up
/// bettercap. Running the coordinator here would duplicate that cleanup and
/// could race with the service restart.
final class PowerService implements IPowerService {
  PowerService({
    required IPowerRepository repository,
    required IAppShutdownCoordinator shutdownCoordinator,
  }) : _repository = repository,
       _shutdownCoordinator = shutdownCoordinator;

  static const String errorCode = 'power_action_failed';

  final IPowerRepository _repository;
  final IAppShutdownCoordinator _shutdownCoordinator;

  @override
  Future<RunPowerActionOutput> runPowerAction(RunPowerActionInput input) async {
    if (input.action != PowerAction.restartApp) {
      try {
        await _shutdownCoordinator.run();
      } catch (error) {
        return RunPowerActionFailed(
          CouldNotExecute(errorCode, details: '$error'),
        );
      }
    }

    final result = await _repository.run(PowerActionQuery(input.action));
    return result.fold(
      onSuccess: (_) => const RunPowerActionSuccess(),
      onFailure: RunPowerActionFailed.new,
    );
  }
}
