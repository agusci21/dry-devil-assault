/// Comandos que se envían al motor en orden.
final class RunBettercapCommandsQuery {
  const RunBettercapCommandsQuery(this.commands);

  /// Comandos sin sanear; el repositorio valida cada uno antes de enviarlo.
  final List<String> commands;
}
