import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_device.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_job.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_live_status.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_wordlist_catalog.dart';
import 'package:dry_devil/modules/hashcat/repositories/hashcat/query/hashcat_queries.dart';

/// Acceso a hashcat, sus artefactos y el historial persistido de trabajos.
///
/// Mantiene como máximo un proceso activo. Todo error de I/O se normaliza a
/// `AppError`; nunca se propaga una excepción al llamador.
abstract interface class IHashcatRepository {
  Future<Result<List<HashcatDevice>>> detectDevices();

  Future<Result<HashcatWordlistCatalog>> listWordlists(
    ListHashcatWordlistsQuery query,
  );

  Future<Result<String>> writeSsidWordlist(WriteSsidWordlistQuery query);

  Future<Result<HashcatJob>> startJob(StartHashcatJobCommand command);

  Future<Result<HashcatJob>> restoreJob(RestoreHashcatJobCommand command);

  /// Pausa, reanuda o detiene el run activo.
  Future<Result<void>> controlJob(HashcatJobControlCommand command);

  Future<Result<HashcatLiveStatus>> readStatus(HashcatLiveStatusQuery query);

  Future<Result<List<HashcatJob>>> loadJobs(LoadHashcatJobsQuery query);

  /// Lee todos los trabajos persistidos **sin** el tope de [loadJobs] ni la
  /// retención de 30 días.
  ///
  /// Es una lectura histórica de solo lectura (insights de actividad por red):
  /// no normaliza jobs huérfanos ni borra los expirados.
  Future<Result<List<HashcatJob>>> loadJobsForInsights();

  Future<Result<void>> deleteJob(DeleteHashcatJobCommand command);

  /// Persiste un trabajo sin tocar el run activo.
  ///
  /// Devuelve `Failure(InvalidOperation)` si el trabajo está activo; el
  /// llamador decide si es un conflicto o un no-op.
  Future<Result<bool>> save(SaveHashcatJobCommand command);
}
