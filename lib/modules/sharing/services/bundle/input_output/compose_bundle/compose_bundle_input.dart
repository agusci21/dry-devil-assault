import 'package:dry_devil/modules/sharing/entities/sharing_manifest.dart';

/// Archivo local que se empaqueta en `artifacts/<sha256>.<ext>`.
///
/// [id] es el identificador estable que usan `captures[].hashEntryId`,
/// `captures[].captureEntryId` y `jobs[].hashEntryId` dentro del manifest.
final class BundleSource {
  const BundleSource({
    required this.id,
    required this.role,
    required this.filePath,
    required this.ext,
    this.ssid,
    this.bssid,
    this.source,
  });

  final String id;

  /// `hash` | `capture` | `potfile` | `report`.
  final String role;

  /// Ruta absoluta del archivo a incluir.
  final String filePath;

  /// Extensión sin punto (`hc22000`, `pcapng`, `potfile`, …).
  final String ext;
  final String? ssid;
  final String? bssid;

  /// Referencia opcional al origen (`{kind, id}`), informativa.
  final Map<String, dynamic>? source;
}

/// Entrada de `compose`: manifest armado, archivos locales y destino.
final class ComposeBundleInput {
  const ComposeBundleInput({
    required this.manifest,
    required this.sources,
    required this.destinationPath,
    this.encrypt = false,
    this.passphrase,
  });

  /// Capturas, jobs y resultados ya armados; `entries` puede venir vacío.
  final SharingManifest manifest;
  final List<BundleSource> sources;

  /// Ruta del `.ddshare` de salida (se escribe con permisos `0600`).
  final String destinationPath;
  final bool encrypt;

  /// Obligatoria (no vacía) cuando [encrypt] es `true`.
  final String? passphrase;
}
