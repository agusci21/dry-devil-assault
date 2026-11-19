import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/import_bundle/input_output/import_bundle/import_bundle_output.dart';

/// Resultado de `FetchBundle`.
sealed class FetchBundleOutput {
  const FetchBundleOutput();
}

final class FetchBundleSuccess extends FetchBundleOutput {
  const FetchBundleSuccess({required this.downloadedPath, this.imported});

  /// Ruta del `.ddshare` descargado en el directorio `incoming`.
  final String downloadedPath;

  /// Resumen de la importación; `null` si no se pidió importar tras descargar.
  final ImportBundleSuccess? imported;
}

final class FetchBundleFailed extends FetchBundleOutput {
  const FetchBundleFailed(this.error);

  final AppError error;
}
