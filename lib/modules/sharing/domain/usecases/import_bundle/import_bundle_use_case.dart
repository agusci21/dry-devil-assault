import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/integrations/hashcat/i_hashcat_files.dart';
import 'package:dry_devil/integrations/hcx_output/i_hcx_capture_files.dart';
import 'package:dry_devil/integrations/sharing/i_sharing_files.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_record.dart';
import 'package:dry_devil/modules/handshake/repositories/handshake_history/i_handshake_history_repository.dart';
import 'package:dry_devil/modules/handshake/repositories/handshake_history/query/save_handshake_capture_command.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_device.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_job.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_job_status.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_wordlist.dart';
import 'package:dry_devil/modules/hashcat/repositories/hashcat/i_hashcat_repository.dart';
import 'package:dry_devil/modules/hashcat/repositories/hashcat/query/hashcat_queries.dart';
import 'package:dry_devil/modules/sharing/domain/import_id.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/import_bundle/i_import_bundle_use_case.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/import_bundle/input_output/import_bundle/import_bundle_input.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/import_bundle/input_output/import_bundle/import_bundle_output.dart';
import 'package:dry_devil/modules/sharing/entities/cracked_network.dart';
import 'package:dry_devil/modules/sharing/entities/imported_ref.dart';
import 'package:dry_devil/modules/sharing/entities/sharing_bundle.dart';
import 'package:dry_devil/modules/sharing/entities/sharing_json.dart';
import 'package:dry_devil/modules/sharing/entities/sharing_manifest.dart';
import 'package:dry_devil/modules/sharing/repositories/sharing_bundles/i_sharing_bundles_repository.dart';
import 'package:dry_devil/modules/sharing/repositories/sharing_bundles/query/sharing_bundle_queries.dart';
import 'package:dry_devil/modules/sharing/repositories/sharing_imports/i_sharing_imports_repository.dart';
import 'package:dry_devil/modules/sharing/repositories/sharing_imports/query/sharing_import_queries.dart';
import 'package:dry_devil/modules/sharing/repositories/sharing_results/i_sharing_results_repository.dart';
import 'package:dry_devil/modules/sharing/repositories/sharing_results/query/sharing_result_queries.dart';
import 'package:dry_devil/modules/sharing/services/bundle/i_bundle_service.dart';
import 'package:dry_devil/modules/sharing/services/bundle/input_output/read_bundle/read_bundle_input.dart';
import 'package:dry_devil/modules/sharing/services/bundle/input_output/read_bundle/read_bundle_output.dart';

const String _codeImportFailed = 'sharing_import_failed';

/// Índice base de los ids locales de jobs importados.
///
/// Deja un margen amplio respecto de las capturas del mismo paquete para que
/// `importId(now, index)` no colisione entre ambos tipos.
const int _jobIndexBase = 1000;

/// Índice base de los ids locales de hashes materializados sin captura.
///
/// Separado de [_jobIndexBase] para que el archivo de hash y el job importado
/// del mismo paquete nunca compartan id local.
const int _hashFallbackIndexBase = 2000;

/// `IImportBundleUseCase` implementation.
///
/// Lee el paquete con `IBundleService`, materializa capturas y resultados como
/// propios (con provenance discreta), reconstruye los jobs terminados y guarda
/// el resumen en el historial. Sin `dart:io`: todo pasa por repositorios e
/// integraciones; los fallos son valores tipados.
final class ImportBundleUseCase implements IImportBundleUseCase {
  ImportBundleUseCase({
    required IBundleService bundles,
    required IHcxCaptureFiles hcx,
    required IHandshakeHistoryRepository history,
    required IHashcatRepository hashcat,
    required IHashcatFiles hashcatFiles,
    required ISharingImportsRepository imports,
    required ISharingBundlesRepository bundlesHistory,
    required ISharingResultsRepository results,
    required ISharingFiles files,
  }) : _bundles = bundles,
       _hcx = hcx,
       _history = history,
       _hashcat = hashcat,
       _hashcatFiles = hashcatFiles,
       _imports = imports,
       _bundlesHistory = bundlesHistory,
       _results = results,
       _files = files;

  final IBundleService _bundles;
  final IHcxCaptureFiles _hcx;
  final IHandshakeHistoryRepository _history;
  final IHashcatRepository _hashcat;
  final IHashcatFiles _hashcatFiles;
  final ISharingImportsRepository _imports;
  final ISharingBundlesRepository _bundlesHistory;
  final ISharingResultsRepository _results;
  final ISharingFiles _files;

  @override
  Future<ImportBundleOutput> execute(ImportBundleInput input) async {
    final read = await _bundles.read(
      ReadBundleInput(path: input.path, passphrase: input.passphrase),
    );
    if (read is ReadBundleFailed) return ImportBundleFailed(read.error);
    final extracted = read as ReadBundleSuccess;

    final manifest = extracted.manifest;
    final now = DateTime.now().toUtc();
    final artifactPathById = <String, String>{
      for (final artifact in extracted.artifacts)
        artifact.entry.id: artifact.filePath,
    };
    final localHashPathByEntryId = <String, String>{};

    var captures = 0;
    var jobs = 0;
    var keys = 0;
    var conflicts = 0;
    var skipped = 0;

    try {
      for (var index = 0; index < manifest.captures.length; index++) {
        final captureRef = manifest.captures[index];
        final key = _importKey(
          manifest.bundleId,
          ImportedKind.capture,
          captureRef.sourceRecordId,
        );
        final existing = await _imports.has(HasImportQuery(key: key));
        if (existing is Failure<bool>) {
          return ImportBundleFailed(existing.error);
        }
        if ((existing as Success<bool>).value) {
          // La captura ya está importada, pero un job del mismo paquete puede
          // llegar en esta pasada: se recupera el id local para resolver su
          // hashPath sin volver a materializar la captura.
          final imported = await _imports.find(FindImportQuery(key: key));
          if (imported is Failure<ImportedRef?>) {
            return ImportBundleFailed(imported.error);
          }
          final ref = (imported as Success<ImportedRef?>).value;
          if (ref != null) {
            final paths = await _hcx.prepare(ref.localRecordId);
            localHashPathByEntryId[captureRef.hashEntryId] = paths.hashPath;
          }
          skipped++;
          continue;
        }

        final hashArtifactPath = artifactPathById[captureRef.hashEntryId];
        if (hashArtifactPath == null) {
          skipped++;
          continue;
        }
        final lines = await _hcx.readLines(hashArtifactPath);
        if (lines.isEmpty) {
          skipped++;
          continue;
        }

        var localIndex = index;
        var localId = importId(now, localIndex);
        while (await _hcx.exists((await _hcx.prepare(localId)).hashPath)) {
          localIndex++;
          localId = importId(now, localIndex);
        }
        final paths = await _hcx.prepare(localId);
        await _hcx.writeLines(paths.hashPath, lines);

        String? capturePath;
        final captureEntryId = captureRef.captureEntryId;
        if (captureEntryId != null) {
          final captureArtifactPath = artifactPathById[captureEntryId];
          if (captureArtifactPath != null) {
            await _hcx.copyInto(captureArtifactPath, paths.pcapngPath);
            capturePath = paths.pcapngPath;
          }
        }

        final parsed = HandshakeRecord.fromMap(captureRef.record);
        if (parsed == null) {
          skipped++;
          await _deleteArtifacts(paths);
          continue;
        }

        final record = parsed.copyWith(
          id: localId,
          hashPath: paths.hashPath,
          capturePath: capturePath,
          originDeviceId: manifest.origin.deviceId,
          originDeviceLabel: manifest.origin.deviceLabel,
          originBundleId: manifest.bundleId,
          importedAt: now,
        );
        final saved = await _history.save(SaveHandshakeCaptureCommand(record));
        if (saved is Failure<bool>) {
          skipped++;
          await _deleteArtifacts(paths);
          continue;
        }

        final registered = await _imports.register(
          RegisterImportCommand(
            ref: ImportedRef(
              bundleId: manifest.bundleId,
              kind: ImportedKind.capture,
              sourceDeviceId: manifest.origin.deviceId,
              sourceRecordId: captureRef.sourceRecordId,
              localRecordId: localId,
              importedAt: now,
            ),
          ),
        );
        if (registered is Failure<bool>) {
          return ImportBundleFailed(registered.error);
        }
        captures++;
        localHashPathByEntryId[captureRef.hashEntryId] = paths.hashPath;
      }

      final networks = await _networksByHashKey(
        extracted.results,
        manifest,
        localHashPathByEntryId,
      );
      final importedResults = <CrackedNetwork>[
        for (final entry in extracted.results)
          CrackedNetwork(
            hashKey: entry.hashKey,
            rawHash: entry.rawHash,
            password: entry.password,
            crackedAt: entry.crackedAt,
            sourceDeviceId: entry.sourceDeviceId,
            sourceJobId: entry.sourceJobId,
            ssid: networks[entry.hashKey]?.ssid,
            bssid: networks[entry.hashKey]?.bssid,
          ),
      ];
      if (importedResults.isNotEmpty) {
        final merged = await _results.merge(
          MergeResultsCommand(results: importedResults),
        );
        if (merged is Failure<MergeResultsSummary>) {
          return ImportBundleFailed(merged.error);
        }
        final summary = (merged as Success<MergeResultsSummary>).value;
        keys += summary.saved + summary.replaced;
        conflicts += summary.conflicts;
      }

      if (manifest.jobs.isNotEmpty) {
        final loaded = await _hashcat.loadJobs(const LoadHashcatJobsQuery());
        if (loaded is Failure<List<HashcatJob>>) {
          return ImportBundleFailed(loaded.error);
        }
        final localJobs = List<HashcatJob>.of(
          (loaded as Success<List<HashcatJob>>).value,
        );
        final localJobIds = <String>{for (final job in localJobs) job.id};

        for (var index = 0; index < manifest.jobs.length; index++) {
          final jobRef = manifest.jobs[index];
          final key = _importKey(
            manifest.bundleId,
            ImportedKind.job,
            jobRef.sourceJobId,
          );
          final existing = await _imports.has(HasImportQuery(key: key));
          if (existing is Failure<bool>) {
            return ImportBundleFailed(existing.error);
          }
          if ((existing as Success<bool>).value) {
            skipped++;
            continue;
          }

          var localHashPath = localHashPathByEntryId[jobRef.hashEntryId];
          if (localHashPath == null) {
            // Paquete exportado desde hashcat sin captura asociada: se
            // materializa solo el archivo de hash para que el job exista y sea
            // visible en Hashcat. Sin metadata no se crea un HandshakeRecord.
            final artifactPath = artifactPathById[jobRef.hashEntryId];
            if (artifactPath == null) {
              skipped++;
              continue;
            }
            final lines = await _hcx.readLines(artifactPath);
            if (lines.isEmpty) {
              skipped++;
              continue;
            }
            var hashIndex = _hashFallbackIndexBase + index;
            var hashId = importId(now, hashIndex);
            while (await _hcx.exists((await _hcx.prepare(hashId)).hashPath)) {
              hashIndex++;
              hashId = importId(now, hashIndex);
            }
            final hashPaths = await _hcx.prepare(hashId);
            await _hcx.writeLines(hashPaths.hashPath, lines);
            localHashPath = hashPaths.hashPath;
            localHashPathByEntryId[jobRef.hashEntryId] = localHashPath;
          }

          final findings = _findingsFor(extracted.results, jobRef.sourceJobId);
          HashcatJob? localJob;
          for (final candidate in localJobs) {
            if (candidate.hashPath.trim() == localHashPath.trim() &&
                !candidate.status.isActive) {
              localJob = candidate;
              break;
            }
          }

          if (localJob != null) {
            final mergedFindings = <HashcatFinding>[...localJob.findings];
            final known = <String>{
              for (final finding in mergedFindings) finding.hash,
            };
            for (final finding in findings) {
              if (known.add(finding.hash)) mergedFindings.add(finding);
            }
            final updated = localJob.copyWith(
              findings: mergedFindings,
              updatedAt: now,
              status: HashcatJobStatus.completed,
            );
            final saved = await _hashcat.save(
              SaveHashcatJobCommand(job: updated),
            );
            if (saved is Failure<bool>) {
              skipped++;
              continue;
            }
            localJob = updated;
          } else {
            var localIndex = _jobIndexBase + index;
            var localJobId = importId(now, localIndex);
            while (localJobIds.contains(localJobId)) {
              localIndex++;
              localJobId = importId(now, localIndex);
            }
            final jobPaths = await _hashcatFiles.prepare(localJobId);
            if (findings.isNotEmpty) {
              final content =
                  '${[for (final finding in findings) '${finding.hash}:${finding.password}'].join('\n')}\n';
              await _hashcatFiles.writeText(jobPaths.potfilePath, content);
              await _hashcatFiles.writeText(jobPaths.outfilePath, content);
            }
            final job = HashcatJob(
              id: localJobId,
              createdAt: jobRef.createdAt,
              updatedAt: now,
              targetLabel: jobRef.targetLabel,
              hashPath: localHashPath,
              hashMode: jobRef.hashMode,
              profileId: 'imported',
              wordlistPath: '',
              wordlistSource: HashcatWordlistSource.custom,
              ruleIds: const [],
              deviceId: 0,
              deviceName: manifest.origin.displayLabel,
              deviceType: HashcatDeviceType.cpu,
              autoPauseEnabled: false,
              tempThresholdC: 0,
              status: HashcatJobStatus.completed,
              sessionName: 'imported-${jobRef.sourceJobId}',
              restoreFilePath: jobPaths.restoreFilePath,
              potfilePath: jobPaths.potfilePath,
              outfilePath: jobPaths.outfilePath,
              ssid: jobRef.ssid,
              findings: findings,
            );
            final saved = await _hashcat.save(SaveHashcatJobCommand(job: job));
            if (saved is Failure<bool>) {
              skipped++;
              await _deleteJobQuietly(localJobId);
              continue;
            }
            localJobs.add(job);
            localJobIds.add(localJobId);
            localJob = job;
          }

          final registered = await _imports.register(
            RegisterImportCommand(
              ref: ImportedRef(
                bundleId: manifest.bundleId,
                kind: ImportedKind.job,
                sourceDeviceId: manifest.origin.deviceId,
                sourceRecordId: jobRef.sourceJobId,
                localRecordId: localJob.id,
                sourceJobId: jobRef.sourceJobId,
                localJobId: localJob.id,
                importedAt: now,
              ),
            ),
          );
          if (registered is Failure<bool>) {
            return ImportBundleFailed(registered.error);
          }
          jobs++;
        }
      }

      // El historial es un resumen: su fallo no revierte la ingesta.
      final bundleSize = await _files.fileSize(input.path);
      await _bundlesHistory.save(
        SaveBundleCommand(
          bundle: SharingBundle(
            id: manifest.bundleId,
            bundleId: manifest.bundleId,
            createdAt: manifest.createdAt,
            direction: SharingBundleDirection.import,
            status: SharingBundleStatus.ready,
            path: input.path,
            sizeBytes: bundleSize > 0
                ? bundleSize
                : manifest.entries.fold(
                    0,
                    (total, entry) => total + entry.size,
                  ),
            captureCount: manifest.captures.length,
            entryCount: manifest.entries.length,
            resultCount: manifest.results.length,
            manifest: manifest,
            peerId: manifest.origin.deviceId,
            peerLabel: manifest.origin.deviceLabel,
            importedAt: now,
          ),
        ),
      );

      return ImportBundleSuccess(
        bundleId: manifest.bundleId,
        captures: captures,
        jobs: jobs,
        keys: keys,
        conflicts: conflicts,
        skipped: skipped,
      );
    } catch (_) {
      return ImportBundleFailed(CouldNotExecute(_codeImportFailed));
    } finally {
      await _cleanupExtractDir(extracted.extractDir);
    }
  }

  Future<void> _deleteArtifacts(HcxCaptureFilesPaths paths) async {
    await _deleteQuietly(paths.hashPath);
    await _deleteQuietly(paths.pcapngPath);
  }

  Future<void> _deleteQuietly(String path) async {
    try {
      await _hcx.deleteFile(path);
    } catch (_) {
      // Los archivos huérfanos no referenciados por Hive no bloquean la ingesta.
    }
  }

  Future<void> _deleteJobQuietly(String jobId) async {
    try {
      await _hashcatFiles.deleteJob(jobId);
    } catch (_) {
      // Igual que los artefactos de captura: no hay documento que los apunte.
    }
  }

  Future<void> _cleanupExtractDir(String extractDir) async {
    if (extractDir.trim().isEmpty) return;
    try {
      await _files.deleteRecursive(extractDir);
    } catch (_) {
      // La limpieza del temporal es best effort y nunca cambia el resultado.
    }
  }

  /// Deduplica por `hashKey` para que el potfile reconstruido no repita hashes.
  List<HashcatFinding> _findingsFor(
    List<SharingResultEntry> results,
    String sourceJobId,
  ) {
    final findings = <HashcatFinding>[];
    final seen = <String>{};
    for (final result in results) {
      if (result.sourceJobId != sourceJobId) continue;
      if (!seen.add(result.hashKey)) continue;
      findings.add(
        HashcatFinding(hash: result.rawHash, password: result.password),
      );
    }
    return findings;
  }

  /// Resuelve `ssid`/`bssid` desde el manifest: resultado → job → captura.
  ///
  /// Los resultados no transportan esos metadatos. Si el paquete no trae jobs
  /// (una captura sola crackeada en otro equipo), se busca la captura cuyo
  /// artefacto de hash local contiene la misma línea que el resultado
  /// (comparación normalizada). Si no hay coincidencia, quedan `null`.
  Future<Map<String, _NetworkMetadata>> _networksByHashKey(
    List<SharingResultEntry> results,
    SharingManifest manifest,
    Map<String, String> localHashPathByEntryId,
  ) async {
    final networks = <String, _NetworkMetadata>{};
    for (final result in results) {
      final sourceJobId = result.sourceJobId;
      if (sourceJobId == null) continue;
      final job = _findJob(manifest, sourceJobId);
      if (job == null) continue;
      final capture = _findCapture(manifest, job.hashEntryId);
      if (capture == null) continue;
      networks[result.hashKey] = _NetworkMetadata(
        ssid: sharingString(capture.record['targetSsid']),
        bssid: sharingString(capture.record['targetBssid']),
      );
    }

    // Caché de líneas normalizadas por entrada de hash: cada artefacto se lee
    // una sola vez aunque lo referencien varios resultados.
    final linesByEntryId = <String, Set<String>>{};
    for (final result in results) {
      final resolved = networks[result.hashKey];
      if (resolved != null &&
          (resolved.ssid != null || resolved.bssid != null)) {
        continue;
      }
      final target = _normalizedHashLine(result.rawHash);
      if (target.isEmpty) continue;
      for (final capture in manifest.captures) {
        final localHashPath = localHashPathByEntryId[capture.hashEntryId];
        if (localHashPath == null) continue;
        var lines = linesByEntryId[capture.hashEntryId];
        if (lines == null) {
          final read = await _hcx.readLines(localHashPath);
          lines = {for (final line in read) _normalizedHashLine(line)};
          linesByEntryId[capture.hashEntryId] = lines;
        }
        if (!lines.contains(target)) continue;
        networks[result.hashKey] = _NetworkMetadata(
          ssid: sharingString(capture.record['targetSsid']),
          bssid: sharingString(capture.record['targetBssid']),
        );
        break;
      }
    }
    return networks;
  }

  /// Forma canónica de una línea de `.22000` para comparar artefactos.
  String _normalizedHashLine(String line) => line.trim().toLowerCase();

  SharingJobRef? _findJob(SharingManifest manifest, String sourceJobId) {
    for (final job in manifest.jobs) {
      if (job.sourceJobId == sourceJobId) return job;
    }
    return null;
  }

  SharingCaptureRef? _findCapture(
    SharingManifest manifest,
    String hashEntryId,
  ) {
    for (final capture in manifest.captures) {
      if (capture.hashEntryId == hashEntryId) return capture;
    }
    return null;
  }

  String _importKey(String bundleId, ImportedKind kind, String sourceRecordId) {
    return '$bundleId:${kind.name}:$sourceRecordId';
  }
}

/// Metadatos de red que solo se usan para mostrar un resultado importado.
final class _NetworkMetadata {
  const _NetworkMetadata({this.ssid, this.bssid});

  final String? ssid;
  final String? bssid;
}
