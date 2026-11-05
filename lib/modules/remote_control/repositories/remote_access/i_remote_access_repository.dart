import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/remote_control/entities/remote_access_config.dart';
import 'package:dry_devil/modules/remote_control/repositories/remote_access/query/read_remote_access_query.dart';
import 'package:dry_devil/modules/remote_control/repositories/remote_access/query/save_remote_access_command.dart';

/// Persistence contract for the remote control API configuration.
abstract interface class IRemoteAccessRepository {
  Future<Result<RemoteAccessConfig>> read(ReadRemoteAccessQuery query);

  Future<Result<bool>> save(SaveRemoteAccessCommand command);
}
