import 'package:dry_devil/core/errors/app_error.dart';

/// Result of saving one scan.
sealed class SaveNmapScanOutput {
  const SaveNmapScanOutput();
}

final class SaveNmapScanSuccess extends SaveNmapScanOutput {
  const SaveNmapScanSuccess();
}

final class SaveNmapScanFailed extends SaveNmapScanOutput {
  const SaveNmapScanFailed(this.error);

  final AppError error;
}
