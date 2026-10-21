import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/nmap/entities/nmap_session.dart';

/// Result of starting an Nmap scan.
sealed class StartNmapScanOutput {
  const StartNmapScanOutput();
}

final class StartNmapScanSuccess extends StartNmapScanOutput {
  const StartNmapScanSuccess(this.session);

  final NmapSession session;
}

final class StartNmapScanFailed extends StartNmapScanOutput {
  const StartNmapScanFailed(this.error);

  final AppError error;
}
