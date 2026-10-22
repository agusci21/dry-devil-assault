import 'package:dry_devil/modules/nmap/entities/nmap_scan_record.dart';

/// Command to persist one finished scan.
final class SaveNmapScanCommand {
  const SaveNmapScanCommand(this.record);

  final NmapScanRecord record;
}
