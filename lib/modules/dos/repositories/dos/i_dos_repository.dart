import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/dos/entities/dos_capabilities.dart';
import 'package:dry_devil/modules/dos/entities/dos_process_handle.dart';
import 'package:dry_devil/modules/dos/repositories/dos/query/dos_start_command.dart';
import 'package:dry_devil/modules/dos/repositories/dos/query/probe_dos_capabilities_query.dart';

/// Access to the host capabilities and processes used by the DoS feature.
abstract interface class IDosRepository {
  /// Detects root, installed tools and interfaces.
  Future<Result<DosCapabilities>> probeCapabilities(
    ProbeDosCapabilitiesQuery query,
  );

  /// Starts the process described by [command] without a shell.
  Future<Result<DosProcessHandle>> start(DosStartCommand command);
}
