import 'package:equatable/equatable.dart';

import 'package:dry_devil/modules/remote_control/entities/remote_access_config.dart';

/// Command to persist the remote access configuration.
final class SaveRemoteAccessCommand extends Equatable {
  const SaveRemoteAccessCommand(this.config);

  final RemoteAccessConfig config;

  @override
  List<Object?> get props => [config];
}
