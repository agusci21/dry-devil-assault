import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/sharing/services/artifacts/input_output/artifact_models.dart';

/// Transferencia de paquetes `.ddshare` por un carril separado del control.
///
/// El servicio es la única capa con I/O de archivos: [ControlSession] solo
/// traduce mensajes NDJSON y `IControlOperation` no participa. Hay un lease
/// único (una descarga o una subida a la vez); el carril no toma el `_active`
/// del control, así que `execute` sigue funcionando durante una transferencia.
///
/// Todos los fallos son [AppError] tipados: `artifact_busy` cuando el lease está
/// ocupado, `artifact_not_found` para un id/transferencia desconocida,
/// `artifact_bad_index`/`artifact_invalid_chunk` para un chunk fuera de orden,
/// `sharing_bundle_corrupt` si la subida no coincide con tamaño/sha256 y
/// `artifact_io_failed` para fallos de infraestructura.
abstract interface class IArtifactTransferService {
  /// Inventario de paquetes disponibles (repositorio + `bundles/`).
  Future<Result<List<ArtifactDescriptor>>> list();

  /// Abre una descarga y toma el lease. `totalChunks` se calcula del tamaño.
  Future<Result<DownloadHandle>> openDownload(String artifactId);

  /// Lee el chunk [index] (máximo [artifactChunkSize] bytes; el último es más
  /// corto).
  Future<Result<List<int>>> readChunk(String transferId, int index);

  /// Crea `work/<transferId>.part` (0600) y toma el lease.
  ///
  /// [size] se limita a [artifactMaxBytes] y [sha256] debe ser hex de 64
  /// caracteres. El nombre se sanea al registrar la subida.
  Future<Result<UploadHandle>> beginUpload({
    required String name,
    required int size,
    required String sha256,
  });

  /// Escribe el chunk [index] de forma secuencial y en modo append.
  Future<Result<void>> appendChunk(
    String transferId,
    int index,
    List<int> bytes,
  );

  /// Verifica tamaño y sha256, mueve a `incoming/` con un nombre único, registra
  /// el [SharingBundle] y libera el lease. Si la verificación falla borra el
  /// parcial y devuelve `CouldNotExecute('sharing_bundle_corrupt')`.
  Future<Result<ArtifactDescriptor>> finishUpload(String transferId);

  /// Borra el parcial de una subida, libera el lease y es idempotente.
  Future<Result<void>> abort(String transferId);
}
