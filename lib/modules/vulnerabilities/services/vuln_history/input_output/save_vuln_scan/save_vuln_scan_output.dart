import 'package:dry_devil/core/errors/app_error.dart';

/// Resultado de guardar una corrida en el historial.
sealed class SaveVulnScanOutput {
  const SaveVulnScanOutput();
}

final class SaveVulnScanSuccess extends SaveVulnScanOutput {
  const SaveVulnScanSuccess();
}

final class SaveVulnScanFailed extends SaveVulnScanOutput {
  const SaveVulnScanFailed(this.error);

  final AppError error;
}
