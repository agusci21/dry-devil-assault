/// Política de sondeo de un panel de administración de router.
///
/// Es un valor inmutable y puro: no conoce Flutter ni el módulo de auditoría.
final class RouterProbePolicy {
  const RouterProbePolicy({
    this.usesBrowser = false,
    this.maxAttempts = 120,
    this.browserAttempts = 20,
    this.attemptDelay = const Duration(milliseconds: 150),
    this.deadline = const Duration(minutes: 2),
  });

  /// Habilita el intento con WebDriver cuando el login es dinámico.
  final bool usesBrowser;

  /// Tope total de credenciales HTTP a probar.
  final int maxAttempts;

  /// Tope de credenciales a probar con WebDriver.
  final int browserAttempts;

  /// Pausa entre intentos HTTP.
  final Duration attemptDelay;

  /// Tiempo máximo total de la sonda.
  final Duration deadline;
}
