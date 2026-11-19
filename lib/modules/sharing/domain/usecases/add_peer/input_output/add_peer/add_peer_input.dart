import 'package:dry_devil/modules/sharing/entities/sharing_peer.dart';

/// Entrada de `AddPeer`: un enlace de pareo o los datos manuales del peer.
///
/// No conecta con el equipo: solo valida y guarda la libreta. El operador
/// decide cuándo llamar a `PingPeer`.
final class AddPeerInput {
  const AddPeerInput({
    this.pairingUri,
    this.label,
    this.host,
    this.port,
    this.token,
    this.tls = false,
    this.transport = SharingTransport.http,
  });

  /// URI `drydevil://pair?…` (o URL HTTP/WS) leída del QR. Tiene prioridad
  /// sobre [host], [port], [token] y [tls].
  final String? pairingUri;

  /// Etiqueta visible del equipo; vacía si el operador no la escribió.
  final String? label;
  final String? host;
  final int? port;

  /// Token del control API del peer. Es un secreto: nunca se registra.
  final String? token;
  final bool tls;
  final SharingTransport transport;
}
