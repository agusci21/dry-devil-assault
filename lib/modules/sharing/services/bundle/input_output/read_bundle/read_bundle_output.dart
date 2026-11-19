import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/sharing/entities/sharing_manifest.dart';

/// Artefacto verificado y extraído a disco.
final class ExtractedBundleArtifact {
  const ExtractedBundleArtifact({required this.entry, required this.filePath});

  /// Entrada del `manifest.json` que describe el artefacto.
  final SharingArtifactEntry entry;

  /// Ruta local absoluta dentro del directorio de extracción.
  final String filePath;
}

/// Resultado de `IBundleService.read`.
///
/// Solo la variante [ReadBundleSuccess] transporta contenido; los fallos son
/// valores tipados ([ReadBundleFailed]), nunca excepciones de control de flujo.
sealed class ReadBundleOutput {
  const ReadBundleOutput();
}

final class ReadBundleSuccess extends ReadBundleOutput {
  const ReadBundleSuccess({
    required this.manifest,
    required this.artifacts,
    required this.results,
    required this.extractDir,
  });

  final SharingManifest manifest;

  /// Artefactos de `manifest.entries[]` ya verificados y extraídos.
  final List<ExtractedBundleArtifact> artifacts;

  /// Resultados del manifest; si venía vacío, los de `results.json`.
  final List<SharingResultEntry> results;

  /// Directorio raíz donde quedaron `manifest.json`, `results.json` y
  /// `artifacts/`.
  final String extractDir;
}

final class ReadBundleFailed extends ReadBundleOutput {
  const ReadBundleFailed(this.error);

  final AppError error;
}
