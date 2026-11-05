import 'package:equatable/equatable.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/remote_control/entities/remote_api_status.dart';

/// Result of querying or mutating the remote control API listener.
sealed class RemoteApiStatusOutput extends Equatable {
  const RemoteApiStatusOutput();
}

/// The listener and its persisted configuration were read/updated.
final class RemoteApiStatusSuccess extends RemoteApiStatusOutput {
  const RemoteApiStatusSuccess(this.status);

  final RemoteApiStatus status;

  @override
  List<Object?> get props => [status];
}

/// The operation failed; [error] is already normalized.
final class RemoteApiStatusFailed extends RemoteApiStatusOutput {
  const RemoteApiStatusFailed(this.error);

  final AppError error;

  @override
  List<Object?> get props => [error];
}
