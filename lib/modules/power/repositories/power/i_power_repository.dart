import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/power/repositories/power/query/power_action_query.dart';

/// Domain contract to execute a power action on the host.
abstract interface class IPowerRepository {
  Future<Result<void>> run(PowerActionQuery query);
}
