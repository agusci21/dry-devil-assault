/// Borra una ejecución del historial por id.
final class DeleteBettercapRunQuery {
  const DeleteBettercapRunQuery(this.id)
    : assert(id != '', 'El id es obligatorio.');

  /// Identificador del run (sin el prefijo `run_`).
  final String id;
}
