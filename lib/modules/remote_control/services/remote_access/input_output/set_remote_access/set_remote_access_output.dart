import 'package:equatable/equatable.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/remote_control/entities/remote_access_config.dart';

/// Result of validating and persisting the remote access configuration.
sealed class SetRemoteAccessOutput extends Equatable {
  const SetRemoteAccessOutput();
}

final class SetRemoteAccessSuccess extends SetRemoteAccessOutput {
  const SetRemoteAccessSuccess({required this.config, required this.persisted});

  /// The configuration as it was persisted.
  final RemoteAccessConfig config;

  /// Whether the store accepted the write.
  final bool persisted;

  @override
  List<Object?> get props => [config, persisted];
}

final class SetRemoteAccessFailed extends SetRemoteAccessOutput {
  const SetRemoteAccessFailed(this.error);

  final AppError error;

  @override
  List<Object?> get props => [error];
}
