import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/sharing/entities/sharing_bundle.dart';

/// Resultado de `ExportBundle`.
sealed class ExportBundleOutput {
  const ExportBundleOutput();
}

final class ExportBundleSuccess extends ExportBundleOutput {
  const ExportBundleSuccess({
    required this.bundle,
    required this.path,
    required this.capturesCount,
    required this.resultsCount,
  });

  /// Documento guardado en el historial (`direction=export`, `status=ready`).
  final SharingBundle bundle;

  /// Ruta absoluta del `.ddshare` escrito.
  final String path;
  final int capturesCount;
  final int resultsCount;
}

final class ExportBundleFailed extends ExportBundleOutput {
  const ExportBundleFailed(this.error);

  final AppError error;
}
