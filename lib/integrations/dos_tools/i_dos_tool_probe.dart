import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/dos/entities/dos_capabilities.dart';

/// Snapshot of the host capabilities the DoS feature depends on.
///
/// It only inspects the system (`id` and `which`); it never starts a flooding
/// process, changes interfaces or requires a shell.
abstract interface class IDosToolProbe {
  /// Detects root, installed tools and interfaces available right now.
  Future<Result<DosCapabilities>> probe();
}
