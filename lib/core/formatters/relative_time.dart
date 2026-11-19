/// Formato de tiempo relativo para la UI local.
///
/// Dart puro a propósito: sin importar Flutter, para poder usarlo desde
/// cualquier superficie de presentación y testearlo sin widgets.
library;

/// Describe [date] respecto de [now] en español y en forma compacta.
///
/// - Menos de un minuto (o una fecha futura): `ahora`.
/// - `hace 2 min`, `hace 1 h`, `hace 3 d`.
///
/// [now] existe para tests deterministas; en la UI se omite y se usa la hora
/// local actual.
String relative(DateTime date, {DateTime? now}) {
  final reference = now ?? DateTime.now();
  final elapsed = reference.difference(date);
  if (elapsed.isNegative || elapsed.inSeconds < 60) return 'ahora';
  if (elapsed.inMinutes < 60) return 'hace ${elapsed.inMinutes} min';
  if (elapsed.inHours < 24) return 'hace ${elapsed.inHours} h';
  return 'hace ${elapsed.inDays} d';
}
