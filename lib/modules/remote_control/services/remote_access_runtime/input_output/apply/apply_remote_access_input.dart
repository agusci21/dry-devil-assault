import 'package:equatable/equatable.dart';

import 'package:dry_devil/modules/remote_control/entities/remote_access_config.dart';

/// Input for persisting [config] and (re)starting the listener accordingly.
final class ApplyRemoteAccessInput extends Equatable {
  const ApplyRemoteAccessInput(this.config);

  final RemoteAccessConfig config;

  @override
  List<Object?> get props => [config];
}
