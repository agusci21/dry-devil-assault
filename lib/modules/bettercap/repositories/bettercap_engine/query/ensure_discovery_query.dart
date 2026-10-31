import 'package:dry_devil/modules/bettercap/entities/bettercap_constants.dart';

/// Descubrimiento activo de hosts (`net.recon on` + `net.probe on`).
final class EnsureBettercapDiscoveryQuery {
  const EnsureBettercapDiscoveryQuery({
    this.seconds = BettercapConstants.discoverySeconds,
  });

  /// Segundos que se mantiene `net.probe` encendido.
  final int seconds;
}
