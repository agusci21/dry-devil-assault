import 'package:equatable/equatable.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/remote_control/entities/remote_access_config.dart';

/// Result of reading the remote access configuration.
sealed class ReadRemoteAccessOutput extends Equatable {
  const ReadRemoteAccessOutput();
}

final class ReadRemoteAccessSuccess extends ReadRemoteAccessOutput {
  const ReadRemoteAccessSuccess(this.config);

  final RemoteAccessConfig config;

  @override
  List<Object?> get props => [config];
}

final class ReadRemoteAccessFailed extends ReadRemoteAccessOutput {
  const ReadRemoteAccessFailed(this.error);

  final AppError error;

  @override
  List<Object?> get props => [error];
}
