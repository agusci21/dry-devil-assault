import 'package:equatable/equatable.dart';

import 'package:dry_devil/modules/remote_control/entities/remote_access_config.dart';

/// Input for [IRemoteAccessService.set].
final class SetRemoteAccessInput extends Equatable {
  const SetRemoteAccessInput(this.config);

  final RemoteAccessConfig config;

  @override
  List<Object?> get props => [config];
}
