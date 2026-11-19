/// Origen de la selección que se exporta en un `.ddshare`.
enum SharingExportSource { handshake, hashcat }

/// Entrada de `ExportBundle`: una captura o un job y las notas de autorización.
///
/// La validación de selección vive en el caso de uso; la construcción del ZIP,
/// los digests y el envelope quedan en `IBundleService`.
final class ExportBundleInput {
  const ExportBundleInput({
    required this.source,
    required this.id,
    this.includeCaptures = false,
    this.encrypt = true,
    this.passphrase,
    this.note,
    this.scopeNote,
  });

  final SharingExportSource source;

  /// `HandshakeRecord.id` o `HashcatJob.id` según [source].
  final String id;

  /// Incluye el dump crudo (`.pcapng`/`.cap`) cuando existe.
  final bool includeCaptures;

  /// Aplica el envelope `DDSE` cifrado con [passphrase].
  final bool encrypt;
  final String? passphrase;

  /// Nota libre del operador (`authorization.operatorNote`).
  final String? note;

  /// Alcance autorizado de la auditoría (`authorization.scopeNote`).
  final String? scopeNote;
}
