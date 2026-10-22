import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/nmap/entities/nmap_scan_record.dart';

/// Result of reading the saved scan history.
sealed class GetNmapHistoryOutput {
  const GetNmapHistoryOutput();
}

final class GetNmapHistorySuccess extends GetNmapHistoryOutput {
  const GetNmapHistorySuccess(this.records);

  final List<NmapScanRecord> records;
}

final class GetNmapHistoryFailed extends GetNmapHistoryOutput {
  const GetNmapHistoryFailed(this.error);

  final AppError error;
}
