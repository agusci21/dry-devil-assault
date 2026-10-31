import 'package:dry_devil/modules/bettercap/entities/bettercap_constants.dart';

/// Entrada para ejecutar un descubrimiento activo de hosts.
final class DiscoverBettercapHostsInput {
  const DiscoverBettercapHostsInput({
    this.seconds = BettercapConstants.discoverySeconds,
  });

  /// Segundos que se mantiene encendido `net.probe`.
  final int seconds;
}
