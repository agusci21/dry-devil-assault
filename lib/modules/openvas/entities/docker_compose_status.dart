import 'package:equatable/equatable.dart';

/// Estado del proyecto Docker Compose de OpenVAS.
final class DockerComposeStatus extends Equatable {
  const DockerComposeStatus({
    required this.dockerInstalled,
    required this.composeInstalled,
    required this.projectPresent,
    required this.running,
    required this.serviceCount,
    required this.runningCount,
  });

  /// `docker --version` respondió correctamente.
  final bool dockerInstalled;

  /// `docker compose version` respondió correctamente.
  final bool composeInstalled;

  /// El compose extraído existe en el directorio de trabajo de la app.
  final bool projectPresent;

  /// Al menos un servicio del proyecto está en estado `running`.
  final bool running;

  /// Servicios devueltos por `docker compose ps`.
  final int serviceCount;

  /// Servicios en estado `running` según `docker compose ps`.
  final int runningCount;

  @override
  List<Object?> get props => [
    dockerInstalled,
    composeInstalled,
    projectPresent,
    running,
    serviceCount,
    runningCount,
  ];
}
