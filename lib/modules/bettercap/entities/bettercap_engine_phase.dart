/// Fase del motor Bettercap tal como la muestra la UI.
///
/// Refleja el ciclo de vida del proceso gestionado, no el plan en curso.
enum BettercapEnginePhase {
  missing('Sin instalar'),
  orphan('Huérfano'),
  stopped('Detenido'),
  starting('Iniciando'),
  ready('Listo'),
  running('Ejecutando'),
  stopping('Deteniendo'),
  failed('Error'),
  degraded('Degradado');

  const BettercapEnginePhase(this.label);

  /// Etiqueta corta en español para el header y los banners.
  final String label;
}

/// Fase del asistente/ejecución de un plan.
enum BettercapPlanPhase {
  idle('Sin plan'),
  configuring('Configurando'),
  starting('Iniciando'),
  running('En ejecución'),
  stopping('Deteniendo'),
  finished('Finalizado'),
  failed('Error');

  const BettercapPlanPhase(this.label);

  /// Etiqueta corta en español para el header y los banners.
  final String label;
}

/// Vista activa del panel Bettercap.
enum BettercapView {
  session('Sesión'),
  hosts('Hosts'),
  events('Eventos'),
  plan('Plan');

  const BettercapView(this.label);

  /// Etiqueta usada por el selector de vistas.
  final String label;
}

/// Motivo por el que terminó una ejecución.
enum BettercapStopReason {
  manual('Manual'),
  timeout('Tiempo agotado'),
  engineLost('Motor perdido'),
  appExit('Cierre de la app'),
  failed('Fallo');

  const BettercapStopReason(this.label);

  /// Etiqueta corta en español para el historial.
  final String label;
}

/// Resultado de una ejecución registrada.
enum BettercapRunResult {
  stopped('Detenido'),
  failed('Fallido');

  const BettercapRunResult(this.label);

  /// Etiqueta corta en español para el historial.
  final String label;
}
