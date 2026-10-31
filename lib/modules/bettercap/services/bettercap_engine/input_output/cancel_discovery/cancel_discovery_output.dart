/// Resultado de cancelar el descubrimiento activo.
///
/// La cancelación es síncrona e idempotente en el repositorio, por lo que no
/// tiene camino de error: no abre sockets ni persiste nada.
sealed class CancelBettercapDiscoveryOutput {
  const CancelBettercapDiscoveryOutput();
}

final class CancelBettercapDiscoverySuccess
    extends CancelBettercapDiscoveryOutput {
  const CancelBettercapDiscoverySuccess();
}
