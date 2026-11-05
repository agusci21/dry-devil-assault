import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/field_control/entities/field_service_status.dart';
import 'package:dry_devil/modules/field_control/repositories/field_control/query/read_field_status_query.dart';
import 'package:dry_devil/modules/field_control/repositories/field_control/query/run_field_action_query.dart';

/// Domain contract to inspect and control the field scripts.
abstract interface class IFieldControlRepository {
  /// Reads `status --json` for [ReadFieldStatusQuery.service].
  Future<Result<FieldServiceStatus>> readStatus(ReadFieldStatusQuery query);

  /// Runs an action on the script (see [RunFieldActionQuery]).
  Future<Result<void>> run(RunFieldActionQuery query);
}
