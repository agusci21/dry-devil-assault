import 'package:equatable/equatable.dart';

import 'package:dry_devil/modules/settings/entities/app_settings.dart';

/// Command to persist the application settings.
final class SaveSettingsCommand extends Equatable {
  const SaveSettingsCommand(this.settings);

  final AppSettings settings;

  @override
  List<Object?> get props => [settings];
}
