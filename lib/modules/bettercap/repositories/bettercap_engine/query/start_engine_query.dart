/// Arranque del motor Bettercap sobre una interfaz concreta.
final class StartBettercapEngineQuery {
  const StartBettercapEngineQuery({required this.interfaceName});

  /// Interfaz de red elegida (`eth0`, `wlan0`, …).
  final String interfaceName;
}
