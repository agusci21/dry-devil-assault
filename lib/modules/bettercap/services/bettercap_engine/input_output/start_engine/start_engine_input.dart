/// Entrada para arrancar el motor Bettercap sobre una interfaz.
final class StartBettercapEngineInput {
  const StartBettercapEngineInput({required this.interfaceName});

  /// Interfaz de red elegida (`eth0`, `wlan0`, …).
  final String interfaceName;
}
