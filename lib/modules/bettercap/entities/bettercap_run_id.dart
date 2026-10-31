import 'dart:math';

/// Genera identificadores de ejecución con formato `yyyyMMdd-HHmmss-<4hex>`.
///
/// El identificador usa la hora local y es la vez el `id` del run, la clave
/// Hive (`run_<id>`) y el nombre base de la exportación (`<id>.jsonl`). El
/// reloj y el generador aleatorio son inyectables para tests deterministas.
abstract final class BettercapRunId {
  /// Formato exacto aceptado.
  static final RegExp pattern = RegExp(r'^\d{8}-\d{6}-[0-9a-f]{4}$');

  /// Genera un identificador nuevo.
  static String generate({DateTime? now, Random? random}) {
    final local = (now ?? DateTime.now()).toLocal();
    final suffix = (random ?? Random())
        .nextInt(0x10000)
        .toRadixString(16)
        .padLeft(4, '0');
    return '${_date(local)}-${_time(local)}-$suffix';
  }

  /// Valida el formato sin construir un identificador.
  static bool isValid(String value) => pattern.hasMatch(value);

  static String _date(DateTime value) {
    return '${value.year.toString().padLeft(4, '0')}'
        '${value.month.toString().padLeft(2, '0')}'
        '${value.day.toString().padLeft(2, '0')}';
  }

  static String _time(DateTime value) {
    return '${value.hour.toString().padLeft(2, '0')}'
        '${value.minute.toString().padLeft(2, '0')}'
        '${value.second.toString().padLeft(2, '0')}';
  }
}
