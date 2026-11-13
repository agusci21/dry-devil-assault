import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/dos/entities/dos_run_config.dart';

/// Builds the argv list for a validated DoS configuration.
///
/// Implementations must never invoke a shell: every flag and value is a
/// separate token. They never start processes either; that belongs to the
/// repository/supervisor layer.
abstract interface class IDosArgvBuilder {
  Result<List<String>> build(DosRunConfig config);
}
