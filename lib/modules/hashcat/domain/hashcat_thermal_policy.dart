import 'package:equatable/equatable.dart';

/// Nivel térmico derivado de la última muestra del sensor.
enum HashcatThermalLevel { normal, warning, critical }

/// Política térmica del módulo hashcat.
///
/// El aviso no detiene el job: solo la auto-pausa (opcional) lo hace.
final class HashcatThermalPolicy extends Equatable {
  const HashcatThermalPolicy({
    this.warnCelsius = 75.0,
    this.pauseCelsius = 80.0,
    this.autoPauseEnabled = false,
  });

  final double warnCelsius;
  final double pauseCelsius;
  final bool autoPauseEnabled;

  /// Umbral de pausa normalizado: siempre por encima del aviso.
  double get effectivePauseCelsius =>
      pauseCelsius > warnCelsius ? pauseCelsius : warnCelsius + 1;

  HashcatThermalLevel levelFor(double? celsius) {
    if (celsius == null) return HashcatThermalLevel.normal;
    if (celsius >= effectivePauseCelsius) return HashcatThermalLevel.critical;
    if (celsius >= warnCelsius) return HashcatThermalLevel.warning;
    return HashcatThermalLevel.normal;
  }

  /// La pausa solo aplica si está habilitada y se alcanza el umbral.
  bool shouldPause(double? celsius) {
    if (!autoPauseEnabled || celsius == null) return false;
    return celsius >= effectivePauseCelsius;
  }

  /// Texto corto en español para la UI.
  String describe(double? celsius) {
    if (celsius == null) return 'Temperatura no disponible';
    return switch (levelFor(celsius)) {
      HashcatThermalLevel.critical =>
        'Temperatura crítica: ${celsius.toStringAsFixed(1)} °C',
      HashcatThermalLevel.warning =>
        'Temperatura alta: ${celsius.toStringAsFixed(1)} °C',
      HashcatThermalLevel.normal =>
        'Temperatura normal: ${celsius.toStringAsFixed(1)} °C',
    };
  }

  @override
  List<Object?> get props => [warnCelsius, pauseCelsius, autoPauseEnabled];
}
