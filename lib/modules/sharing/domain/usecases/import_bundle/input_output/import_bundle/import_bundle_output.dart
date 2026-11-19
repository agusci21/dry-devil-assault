import 'package:dry_devil/core/errors/app_error.dart';

/// Resultado de `ImportBundle`.
sealed class ImportBundleOutput {
  const ImportBundleOutput();
}

final class ImportBundleSuccess extends ImportBundleOutput {
  const ImportBundleSuccess({
    required this.bundleId,
    this.captures = 0,
    this.jobs = 0,
    this.keys = 0,
    this.conflicts = 0,
    this.skipped = 0,
  });

  /// `bundleId` del paquete importado.
  final String bundleId;

  /// Capturas materializadas en `handshake_captures` en esta pasada.
  final int captures;

  /// Jobs de hashcat materializados en esta pasada.
  final int jobs;

  /// Contraseñas insertadas o reemplazadas en `sharing_results`.
  final int keys;

  /// Contraseñas que empataron con una existente y se conservó la local.
  final int conflicts;

  /// Entradas omitidas por idempotencia, falta de artefacto o `record` inválido.
  final int skipped;
}

final class ImportBundleFailed extends ImportBundleOutput {
  const ImportBundleFailed(this.error);

  final AppError error;
}
