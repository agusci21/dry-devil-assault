/// Entrada de `SendBundle`: peer destino y paquete local a enviar.
final class SendBundleInput {
  const SendBundleInput({required this.peerId, required this.bundleId});

  final String peerId;

  /// `SharingBundle.bundleId` del paquete ya exportado.
  final String bundleId;
}
