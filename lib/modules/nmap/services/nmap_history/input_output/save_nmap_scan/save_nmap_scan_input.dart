import 'package:dry_devil/modules/nmap/entities/nmap_scan_record.dart';

/// Input to persist a finished scan.
final class SaveNmapScanInput {
  const SaveNmapScanInput(this.record);

  final NmapScanRecord record;
}
