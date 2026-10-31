/// Entrada para refrescar la lista de hosts del motor.
final class RefreshBettercapHostsInput {
  const RefreshBettercapHostsInput({this.force = false});

  /// Fuerza una lectura aunque la UI tenga una copia reciente.
  ///
  /// El repositorio siempre consulta al motor; el flag es informativo para que
  /// la UI decida si muestra el indicador de carga.
  final bool force;
}
