/// Entrada de `FetchBundle`: paquete remoto a descargar y política de import.
final class FetchBundleInput {
  const FetchBundleInput({
    required this.peerId,
    required this.remoteId,
    this.importAfter = true,
    this.passphrase,
  });

  final String peerId;

  /// `RemoteArtifact.id` anunciado por el peer.
  final String remoteId;

  /// Importa el paquete justo después de descargarlo.
  final bool importAfter;

  /// Contraseña del envelope; es un secreto y no se registra.
  final String? passphrase;
}
