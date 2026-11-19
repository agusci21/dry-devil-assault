import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/integrations/device/i_device_identity.dart';
import 'package:dry_devil/integrations/sharing/i_sharing_files.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_record.dart';
import 'package:dry_devil/modules/handshake/repositories/handshake_history/i_handshake_history_repository.dart';
import 'package:dry_devil/modules/handshake/repositories/handshake_history/query/find_all_handshake_captures_query.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_job.dart';
import 'package:dry_devil/modules/hashcat/repositories/hashcat/i_hashcat_repository.dart';
import 'package:dry_devil/modules/hashcat/repositories/hashcat/query/hashcat_queries.dart';
import 'package:dry_devil/modules/sharing/domain/bundle_id.dart';
import 'package:dry_devil/modules/sharing/domain/hash_key.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/export_bundle/i_export_bundle_use_case.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/export_bundle/input_output/export_bundle/export_bundle_input.dart';
import 'package:dry_devil/modules/sharing/domain/usecases/export_bundle/input_output/export_bundle/export_bundle_output.dart';
import 'package:dry_devil/modules/sharing/entities/sharing_manifest.dart';
import 'package:dry_devil/modules/sharing/repositories/sharing_bundles/i_sharing_bundles_repository.dart';
import 'package:dry_devil/modules/sharing/repositories/sharing_bundles/query/sharing_bundle_queries.dart';
import 'package:dry_devil/modules/sharing/services/bundle/i_bundle_service.dart';
import 'package:dry_devil/modules/sharing/services/bundle/input_output/compose_bundle/compose_bundle_input.dart';
import 'package:dry_devil/modules/sharing/services/bundle/input_output/compose_bundle/compose_bundle_output.dart';

const String _codeSourceNotFound = 'sharing_source_not_found';
const String _codeHashMissing = 'sharing_hash_missing';
const String _codeExportFailed = 'sharing_export_failed';

/// Versión que viaja en `manifest.origin.appVersion`.
const String _appVersion = '0.1.2';

/// `IExportBundleUseCase` implementation.
///
/// Selecciona la captura o el job, arma el manifest v1, delega el ZIP/envelope
/// en `IBundleService` y guarda el resumen en el historial. No toca Hive ni el
/// filesystem directamente: todo pasa por repositorios e integraciones.
final class ExportBundleUseCase implements IExportBundleUseCase {
  ExportBundleUseCase({
    required IHandshakeHistoryRepository handshakes,
    required IHashcatRepository hashcat,
    required IBundleService bundles,
    required ISharingFiles files,
    required ISharingBundlesRepository history,
    required IDeviceIdentity identity,
  }) : _handshakes = handshakes,
       _hashcat = hashcat,
       _bundles = bundles,
       _files = files,
       _history = history,
       _identity = identity;

  final IHandshakeHistoryRepository _handshakes;
  final IHashcatRepository _hashcat;
  final IBundleService _bundles;
  final ISharingFiles _files;
  final ISharingBundlesRepository _history;
  final IDeviceIdentity _identity;

  @override
  Future<ExportBundleOutput> execute(ExportBundleInput input) async {
    final sourceId = input.id.trim();
    if (sourceId.isEmpty) {
      return const ExportBundleFailed(NotFound(_codeSourceNotFound));
    }
    return switch (input.source) {
      SharingExportSource.handshake => _exportHandshake(input, sourceId),
      SharingExportSource.hashcat => _exportHashcat(input, sourceId),
    };
  }

  Future<ExportBundleOutput> _exportHandshake(
    ExportBundleInput input,
    String sourceId,
  ) async {
    final loaded = await _handshakes.findAll(
      const FindAllHandshakeCapturesQuery(),
    );
    if (loaded is Failure<List<HandshakeRecord>>) {
      return ExportBundleFailed(loaded.error);
    }
    final records = (loaded as Success<List<HandshakeRecord>>).value;

    HandshakeRecord? record;
    for (final item in records) {
      if (item.id == sourceId) {
        record = item;
        break;
      }
    }
    if (record == null) {
      return const ExportBundleFailed(NotFound(_codeSourceNotFound));
    }

    final hashPath = record.hashPath?.trim() ?? '';
    if (hashPath.isEmpty || !await _files.exists(hashPath)) {
      return const ExportBundleFailed(NotFound(_codeHashMissing));
    }

    final loadedJobs = await _hashcat.loadJobs(const LoadHashcatJobsQuery());
    if (loadedJobs is Failure<List<HashcatJob>>) {
      return ExportBundleFailed(loadedJobs.error);
    }
    final allJobs = (loadedJobs as Success<List<HashcatJob>>).value;
    final jobs = <HashcatJob>[
      for (final job in allJobs)
        if (job.hashPath.trim() == hashPath) job,
    ];

    final hashEntryId = 'hash-${record.id}';
    final sources = <BundleSource>[
      BundleSource(
        id: hashEntryId,
        role: 'hash',
        filePath: hashPath,
        ext: 'hc22000',
        ssid: record.targetSsid,
        bssid: record.targetBssid,
        source: <String, dynamic>{'kind': 'handshake', 'id': record.id},
      ),
    ];

    String? captureEntryId;
    final capturePath = record.capturePath?.trim() ?? '';
    if (input.includeCaptures &&
        capturePath.isNotEmpty &&
        await _files.exists(capturePath)) {
      captureEntryId = 'capture-${record.id}';
      sources.add(
        BundleSource(
          id: captureEntryId,
          role: 'capture',
          filePath: capturePath,
          ext: _extensionOf(capturePath, fallback: 'pcapng'),
          ssid: record.targetSsid,
          bssid: record.targetBssid,
          source: <String, dynamic>{'kind': 'handshake', 'id': record.id},
        ),
      );
    }

    await _addJobArtifacts(jobs, sources);

    return _writeBundle(
      input: input,
      sources: sources,
      captures: <SharingCaptureRef>[
        SharingCaptureRef(
          sourceRecordId: record.id,
          record: _shareableRecord(record),
          hashEntryId: hashEntryId,
          captureEntryId: captureEntryId,
        ),
      ],
      jobs: jobs,
      hashEntryId: (job) => hashEntryId,
    );
  }

  Future<ExportBundleOutput> _exportHashcat(
    ExportBundleInput input,
    String sourceId,
  ) async {
    final loaded = await _hashcat.loadJobs(const LoadHashcatJobsQuery());
    if (loaded is Failure<List<HashcatJob>>) {
      return ExportBundleFailed(loaded.error);
    }
    final allJobs = (loaded as Success<List<HashcatJob>>).value;

    HashcatJob? job;
    for (final item in allJobs) {
      if (item.id == sourceId) {
        job = item;
        break;
      }
    }
    if (job == null) {
      return const ExportBundleFailed(NotFound(_codeSourceNotFound));
    }

    final hashEntryId = 'hash-${job.id}';
    final jobs = <HashcatJob>[job];
    final sources = <BundleSource>[
      BundleSource(
        id: hashEntryId,
        role: 'hash',
        filePath: job.hashPath,
        ext: 'hc22000',
        ssid: job.ssid,
        source: <String, dynamic>{'kind': 'hashcat', 'id': job.id},
      ),
    ];
    await _addJobArtifacts(jobs, sources);

    final captures = await _capturesForJob(job, hashEntryId, sources, input);

    return _writeBundle(
      input: input,
      sources: sources,
      captures: captures,
      jobs: jobs,
      hashEntryId: (_) => hashEntryId,
    );
  }

  /// Captura cuyo `hashPath` local es el mismo archivo que usa el job.
  ///
  /// El importador reconstruye el `hashPath` desde `manifest.captures`; sin
  /// esta referencia el job exportado por hashcat se saltearía al importar. Si
  /// no hay captura asociada, el job viaja igual y el importador materializa
  /// el hash desde el artefacto.
  Future<List<SharingCaptureRef>> _capturesForJob(
    HashcatJob job,
    String hashEntryId,
    List<BundleSource> sources,
    ExportBundleInput input,
  ) async {
    final jobHashPath = job.hashPath.trim();
    if (jobHashPath.isEmpty) return const <SharingCaptureRef>[];

    final loaded = await _handshakes.findAll(
      const FindAllHandshakeCapturesQuery(),
    );
    if (loaded is Failure<List<HandshakeRecord>>) {
      return const <SharingCaptureRef>[];
    }
    final records = (loaded as Success<List<HandshakeRecord>>).value;

    HandshakeRecord? record;
    for (final item in records) {
      if ((item.hashPath?.trim() ?? '') == jobHashPath) {
        record = item;
        break;
      }
    }
    if (record == null) return const <SharingCaptureRef>[];

    String? captureEntryId;
    final capturePath = record.capturePath?.trim() ?? '';
    if (input.includeCaptures &&
        capturePath.isNotEmpty &&
        await _files.exists(capturePath)) {
      captureEntryId = 'capture-${record.id}';
      sources.add(
        BundleSource(
          id: captureEntryId,
          role: 'capture',
          filePath: capturePath,
          ext: _extensionOf(capturePath, fallback: 'pcapng'),
          ssid: record.targetSsid,
          bssid: record.targetBssid,
          source: <String, dynamic>{'kind': 'handshake', 'id': record.id},
        ),
      );
    }

    return <SharingCaptureRef>[
      SharingCaptureRef(
        sourceRecordId: record.id,
        record: _shareableRecord(record),
        hashEntryId: hashEntryId,
        captureEntryId: captureEntryId,
      ),
    ];
  }

  Future<ExportBundleOutput> _writeBundle({
    required ExportBundleInput input,
    required List<BundleSource> sources,
    required List<SharingCaptureRef> captures,
    required List<HashcatJob> jobs,
    required String Function(HashcatJob job) hashEntryId,
  }) async {
    final origin = SharingOrigin(
      deviceId: await _identity.deviceId(),
      deviceLabel: await _identity.deviceLabel(),
      hostname: await _identity.hostname(),
      appVersion: _appVersion,
      protocolVersion: 1,
    );
    final now = DateTime.now().toUtc();
    final bundleId = newBundleId(now);
    final results = _resultEntries(jobs, origin.deviceId);
    final manifest = SharingManifest(
      bundleId: bundleId,
      createdAt: now,
      origin: origin,
      authorization: SharingAuthorization(
        scopeNote: _nonBlank(input.scopeNote),
        operatorNote: _nonBlank(input.note),
      ),
      captures: captures,
      jobs: <SharingJobRef>[
        for (final job in jobs)
          SharingJobRef(
            sourceJobId: job.id,
            hashEntryId: hashEntryId(job),
            hashMode: job.hashMode,
            ssid: job.ssid,
            targetLabel: job.targetLabel,
            createdAt: job.createdAt,
            finishedAt: job.finishedAt,
            findingsCount: job.findings.length,
          ),
      ],
      results: results,
    );

    try {
      await _files.prepare();
    } catch (error) {
      return ExportBundleFailed(
        CouldNotExecute(_codeExportFailed, details: '$error'),
      );
    }

    final destinationPath = _files.bundlePath('$bundleId.ddshare');
    final composed = await _bundles.compose(
      ComposeBundleInput(
        manifest: manifest,
        sources: sources,
        destinationPath: destinationPath,
        encrypt: input.encrypt,
        passphrase: input.passphrase,
      ),
    );
    if (composed is ComposeBundleFailed) {
      return ExportBundleFailed(composed.error);
    }
    final built = composed as ComposeBundleSuccess;

    final saved = await _history.save(SaveBundleCommand(bundle: built.bundle));
    if (saved is Failure<bool>) {
      return ExportBundleFailed(saved.error);
    }

    return ExportBundleSuccess(
      bundle: built.bundle,
      path: built.path,
      capturesCount: captures.length,
      resultsCount: results.length,
    );
  }

  /// Añade el potfile y el outfile de cada job incluido si existen en disco.
  Future<void> _addJobArtifacts(
    List<HashcatJob> jobs,
    List<BundleSource> sources,
  ) async {
    for (final job in jobs) {
      final potfilePath = job.potfilePath.trim();
      if (potfilePath.isNotEmpty && await _files.exists(potfilePath)) {
        sources.add(
          BundleSource(
            id: 'potfile-${job.id}',
            role: 'potfile',
            filePath: potfilePath,
            ext: _extensionOf(potfilePath, fallback: 'potfile'),
            source: <String, dynamic>{'kind': 'hashcat', 'id': job.id},
          ),
        );
      }
      final outfilePath = job.outfilePath.trim();
      if (outfilePath.isNotEmpty && await _files.exists(outfilePath)) {
        sources.add(
          BundleSource(
            id: 'outfile-${job.id}',
            role: 'potfile',
            filePath: outfilePath,
            ext: _extensionOf(outfilePath, fallback: 'outfile'),
            source: <String, dynamic>{'kind': 'hashcat', 'id': job.id},
          ),
        );
      }
    }
  }

  /// Un resultado por `hashKey`; si dos jobs recuperaron el mismo hash gana el
  /// `crackedAt` más reciente para coincidir con la fusión del importador.
  List<SharingResultEntry> _resultEntries(
    List<HashcatJob> jobs,
    String deviceId,
  ) {
    final byHashKey = <String, SharingResultEntry>{};
    for (final job in jobs) {
      final crackedAt = job.updatedAt.toUtc();
      for (final finding in job.findings) {
        final key = hashKey(finding.hash);
        final previous = byHashKey[key];
        if (previous != null && !crackedAt.isAfter(previous.crackedAt)) {
          continue;
        }
        byHashKey[key] = SharingResultEntry(
          hashKey: key,
          rawHash: finding.hash,
          password: finding.password,
          crackedAt: crackedAt,
          sourceDeviceId: deviceId,
          sourceJobId: job.id,
        );
      }
    }
    return byHashKey.values.toList(growable: false);
  }

  /// Documento del record sin las rutas locales que el receptor reconstruye.
  Map<String, dynamic> _shareableRecord(HandshakeRecord record) {
    final document = record.toMap();
    document.remove('hashPath');
    document.remove('capturePath');
    return document;
  }

  String _extensionOf(String path, {required String fallback}) {
    final name = path.split(RegExp(r'[/\\]')).last.trim();
    final dot = name.lastIndexOf('.');
    if (dot <= 0 || dot == name.length - 1) return fallback;
    return name.substring(dot + 1).toLowerCase();
  }

  String? _nonBlank(String? value) {
    final trimmed = value?.trim() ?? '';
    return trimmed.isEmpty ? null : trimmed;
  }
}
