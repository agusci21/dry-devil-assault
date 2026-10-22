import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/nmap/entities/nmap_host.dart';

/// Result of parsing an nmap XML report.
sealed class ParseNmapReportOutput {
  const ParseNmapReportOutput();
}

final class ParseNmapReportSuccess extends ParseNmapReportOutput {
  const ParseNmapReportSuccess(this.report);

  final NmapScanReport report;
}

final class ParseNmapReportFailed extends ParseNmapReportOutput {
  const ParseNmapReportFailed(this.error);

  final AppError error;
}
