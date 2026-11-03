import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/power/entities/power_action.dart';
import 'package:equatable/equatable.dart';

/// State of the `PowerCubit`.
sealed class PowerState extends Equatable {
  const PowerState();
}

/// Nothing requested yet.
final class PowerIdle extends PowerState {
  const PowerIdle();

  @override
  List<Object?> get props => const [];
}

/// A power action is in progress. The host may already be going down, so the
/// cubit stays here on success instead of returning to idle. An app restart is
/// the exception: it returns to [PowerIdle] once the command succeeds.
final class PowerRunning extends PowerState {
  const PowerRunning(this.action);

  final PowerAction action;

  @override
  List<Object?> get props => [action];
}

/// The power action failed and the operator can dismiss the error.
final class PowerFailed extends PowerState {
  const PowerFailed(this.error);

  final AppError error;

  @override
  List<Object?> get props => [error];
}
