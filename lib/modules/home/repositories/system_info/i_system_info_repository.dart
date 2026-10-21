import 'package:dry_devil/core/entities/system_info.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/home/repositories/system_info/query/get_system_info_query.dart';

/// Domain contract to read the host system snapshot.
abstract class ISystemInfoRepository {
  Future<Result<SystemInfo>> getSystemInfo(GetSystemInfoQuery query);
}
