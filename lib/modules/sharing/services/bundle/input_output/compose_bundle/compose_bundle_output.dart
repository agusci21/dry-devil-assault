import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/sharing/entities/sharing_bundle.dart';
import 'package:dry_devil/modules/sharing/entities/sharing_manifest.dart';

/// Resultado de `IBundleService.compose`.
sealed class ComposeBundleOutput {
  const ComposeBundleOutput();
}

final class ComposeBundleSuccess extends ComposeBundleOutput {
  const ComposeBundleSuccess({
    required this.bundle,
    required this.path,
    required this.entries,
  });

  final SharingBundle bundle;
  final String path;

  /// Inventario recalculado por el servicio (no el `entries` de entrada).
  final List<SharingArtifactEntry> entries;
}

final class ComposeBundleFailed extends ComposeBundleOutput {
  const ComposeBundleFailed(this.error);

  final AppError error;
}
