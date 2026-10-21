import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/nmap/entities/nmap_session.dart';
import 'package:dry_devil/modules/nmap/repositories/nmap/query/privilege_query.dart';
import 'package:dry_devil/modules/nmap/repositories/nmap/query/start_nmap_query.dart';

/// Nmap process access contract.
abstract class INmapRepository {
  /// Whether the current process runs as root (uid 0).
  Future<Result<bool>> isRoot(PrivilegeQuery query);

  /// Starts nmap and returns a live session.
  Future<Result<NmapSession>> start(StartNmapQuery query);
}
