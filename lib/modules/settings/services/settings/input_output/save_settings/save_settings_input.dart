import 'package:equatable/equatable.dart';

import 'package:dry_devil/modules/settings/entities/app_settings.dart';

/// Input for [ISettingsService.save].
final class SaveSettingsInput extends Equatable {
  const SaveSettingsInput(this.settings);

  final AppSettings settings;

  @override
  List<Object?> get props => [settings];
}
