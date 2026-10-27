import 'package:equatable/equatable.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/settings/entities/app_settings.dart';

/// Result of loading the persisted settings.
sealed class LoadSettingsOutput extends Equatable {
  const LoadSettingsOutput();
}

final class LoadSettingsSuccess extends LoadSettingsOutput {
  const LoadSettingsSuccess(this.settings);

  final AppSettings settings;

  @override
  List<Object?> get props => [settings];
}

final class LoadSettingsFailed extends LoadSettingsOutput {
  const LoadSettingsFailed(this.error);

  final AppError error;

  @override
  List<Object?> get props => [error];
}
