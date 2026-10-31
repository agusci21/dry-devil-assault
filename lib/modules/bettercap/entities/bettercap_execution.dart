import 'package:equatable/equatable.dart';

import 'bettercap_plan.dart';

/// Estado de un módulo Bettercap durante una ejecución.
final class BettercapModuleState extends Equatable {
  const BettercapModuleState({required this.name, required this.running});

  /// Identificador del módulo (`arp.spoof`, `net.sniff`, …).
  final String name;

  /// Indica si el módulo está encendido.
  final bool running;

  BettercapModuleState copyWith({String? name, bool? running}) {
    return BettercapModuleState(
      name: name ?? this.name,
      running: running ?? this.running,
    );
  }

  @override
  List<Object?> get props => [name, running];
}

/// Snapshot de la ejecución en curso: el plan y los módulos intentados.
final class BettercapExecution extends Equatable {
  const BettercapExecution({
    required this.plan,
    required this.startedAt,
    this.modules = const [],
  });

  final BettercapPlan plan;
  final DateTime startedAt;

  /// Módulos en el orden en que se intentaron arrancar.
  final List<BettercapModuleState> modules;

  /// Nombres de los módulos actualmente encendidos.
  List<String> get runningModules => [
    for (final module in modules)
      if (module.running) module.name,
  ];

  /// Indica si algún módulo está encendido.
  bool get isRunning => modules.any((module) => module.running);

  /// Devuelve una copia con [modules] reemplazados.
  BettercapExecution copyWith({
    BettercapPlan? plan,
    DateTime? startedAt,
    List<BettercapModuleState>? modules,
  }) {
    return BettercapExecution(
      plan: plan ?? this.plan,
      startedAt: startedAt ?? this.startedAt,
      modules: modules ?? this.modules,
    );
  }

  @override
  List<Object?> get props => [
    plan,
    startedAt,
    modules.map((module) => '${module.name}:${module.running}').join(','),
  ];
}
