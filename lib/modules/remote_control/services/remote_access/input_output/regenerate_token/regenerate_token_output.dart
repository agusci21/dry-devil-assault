import 'package:equatable/equatable.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/remote_control/entities/remote_access_config.dart';

/// Result of regenerating and persisting the remote access token.
sealed class RegenerateTokenOutput extends Equatable {
  const RegenerateTokenOutput();
}

final class RegenerateTokenSuccess extends RegenerateTokenOutput {
  const RegenerateTokenSuccess(this.config);

  /// The configuration with the freshly persisted token.
  final RemoteAccessConfig config;

  @override
  List<Object?> get props => [config];
}

final class RegenerateTokenFailed extends RegenerateTokenOutput {
  const RegenerateTokenFailed(this.error);

  final AppError error;

  @override
  List<Object?> get props => [error];
}
