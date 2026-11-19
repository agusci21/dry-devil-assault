import 'package:dry_devil/modules/hashcat/entities/hashcat_job.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_run_config.dart';

/// Acción de control sobre el run activo.
enum HashcatJobControlAction { pause, resume, stop }

/// Lista los diccionarios del sistema y, si se piden SSID, sus candidatos.
final class ListHashcatWordlistsQuery {
  const ListHashcatWordlistsQuery({
    this.customDirectory,
    this.ssids = const [],
  });

  final String? customDirectory;
  final List<String> ssids;
}

/// Escribe el diccionario derivado de los SSID dentro del directorio del job.
final class WriteSsidWordlistQuery {
  const WriteSsidWordlistQuery({required this.jobId, required this.candidates});

  final String jobId;
  final List<String> candidates;
}

/// Lanza un trabajo nuevo con una configuración validada por el servicio.
final class StartHashcatJobCommand {
  const StartHashcatJobCommand({required this.config});

  final HashcatRunConfig config;
}

/// Reanuda un trabajo persistido usando el restore nativo de hashcat.
final class RestoreHashcatJobCommand {
  const RestoreHashcatJobCommand({required this.jobId});

  final String jobId;
}

/// Pausa, reanuda o detiene el run activo.
final class HashcatJobControlCommand {
  const HashcatJobControlCommand({required this.jobId, required this.action});

  final String jobId;
  final HashcatJobControlAction action;
}

/// Lee las líneas nuevas y el estado de un trabajo.
final class HashcatLiveStatusQuery {
  const HashcatLiveStatusQuery({required this.jobId, this.fromLine = 0});

  final String jobId;
  final int fromLine;
}

/// Carga los trabajos persistidos, del más reciente al más antiguo.
final class LoadHashcatJobsQuery {
  const LoadHashcatJobsQuery();
}

/// Borra un trabajo persistido y su directorio de artefactos.
final class DeleteHashcatJobCommand {
  const DeleteHashcatJobCommand({required this.jobId});

  final String jobId;
}

/// Guarda o actualiza un trabajo ya construido sin iniciar un proceso.
///
/// Lo usa la importación de paquetes y cualquier ajuste de metadatos: el
/// repositorio rechaza pisar un trabajo activo (`running`/`paused`).
final class SaveHashcatJobCommand {
  const SaveHashcatJobCommand({required this.job});

  final HashcatJob job;
}
