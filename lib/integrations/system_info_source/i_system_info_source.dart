import 'package:dry_devil/integrations/system_info_source/system_info_raw.dart';

/// Reads a single raw snapshot of the host OS.
abstract class ISystemInfoSource {
  Future<SystemInfoRaw> read();
}
