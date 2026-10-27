import 'package:equatable/equatable.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/settings/entities/app_settings.dart';

/// Result of validating and persisting the settings.
sealed class SaveSettingsOutput extends Equatable {
  const SaveSettingsOutput();
}

final class SaveSettingsSuccess extends SaveSettingsOutput {
  const SaveSettingsSuccess({required this.settings, required this.persisted});

  /// The settings as they were persisted (with the validated log directory).
  final AppSettings settings;

  /// Whether the store accepted the write.
  final bool persisted;

  @override
  List<Object?> get props => [settings, persisted];
}

final class SaveSettingsFailed extends SaveSettingsOutput {
  const SaveSettingsFailed(this.error);

  final AppError error;

  @override
  List<Object?> get props => [error];
}
