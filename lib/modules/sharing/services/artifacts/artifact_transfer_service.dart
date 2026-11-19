import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:archive/archive_io.dart' as arc;

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/integrations/sharing/i_sharing_files.dart';
import 'package:dry_devil/modules/sharing/entities/sharing_bundle.dart';
import 'package:dry_devil/modules/sharing/repositories/sharing_bundles/i_sharing_bundles_repository.dart';
import 'package:dry_devil/modules/sharing/repositories/sharing_bundles/query/sharing_bundle_queries.dart';
import 'package:dry_devil/modules/sharing/services/artifacts/i_artifact_transfer_service.dart';
import 'package:dry_devil/modules/sharing/services/artifacts/input_output/artifact_models.dart';

const String _codeBusy = 'artifact_busy';
const String _codeNotFound = 'artifact_not_found';
const String _codeInvalidName = 'artifact_invalid_name';
const String _codeInvalidSize = 'artifact_invalid_size';
const String _codeInvalidSha = 'artifact_invalid_sha256';
const String _codeBadIndex = 'artifact_bad_index';
const String _codeInvalidChunk = 'artifact_invalid_chunk';
const String _codeSizeMismatch = 'artifact_size_mismatch';
const String _codeCorrupt = 'sharing_bundle_corrupt';
const String _codeListFailed = 'artifact_list_failed';
const String _codeReadFailed = 'artifact_read_failed';
const String _codeWriteFailed = 'artifact_write_failed';
const String _codePrepareFailed = 'artifact_prepare_failed';
const String _codeRegisterFailed = 'artifact_register_failed';

/// `IArtifactTransferService` sobre [ISharingFiles] y el historial de paquetes.
///
/// Solo hace I/O de archivos y registra el resultado; no construye mensajes
/// NDJSON ni conoce el transporte. El lease es un campo en memoria: una
/// descarga o una subida a la vez por proceso.
final class ArtifactTransferService implements IArtifactTransferService {
  ArtifactTransferService({
    required ISharingFiles files,
    required ISharingBundlesRepository bundles,
  }) : _files = files,
       _bundles = bundles;

  final ISharingFiles _files;
  final ISharingBundlesRepository _bundles;

  /// Un lease a la vez, más una reserva síncrona para cubrir el `await` de la
  /// apertura (dos mensajes concurrentes no deben ganar el lease los dos).
  _Transfer? _lease;
  bool _reserving = false;

  /// Digests ya calculados para no recorrer el mismo paquete en `list` y
  /// `openDownload` seguidos. La clave es la ruta; se invalida por tamaño/mtime.
  final Map<String, _CachedDigest> _digests = <String, _CachedDigest>{};

  static final Random _random = Random();

  bool get _busy => _lease != null || _reserving;

  @override
  Future<Result<List<ArtifactDescriptor>>> list() async {
    final inventory = await _inventory();
    return inventory.fold(
      onSuccess: (items) => Success(<ArtifactDescriptor>[
        for (final item in items) item.descriptor,
      ]),
      onFailure: (error) => Failure<List<ArtifactDescriptor>>(error),
    );
  }

  @override
  Future<Result<DownloadHandle>> openDownload(String artifactId) async {
    if (_busy) return const Failure(InvalidOperation(_codeBusy));
    _reserving = true;
    try {
      final inventory = await _inventory();
      if (inventory is Failure<List<_ResolvedArtifact>>) {
        return Failure<DownloadHandle>(inventory.error);
      }
      final id = artifactId.trim();
      _ResolvedArtifact? match;
      for (final item
          in (inventory as Success<List<_ResolvedArtifact>>).value) {
        if (item.descriptor.id == id) {
          match = item;
          break;
        }
      }
      final resolved = match;
      if (resolved == null) return const Failure(NotFound(_codeNotFound));

      final file = File(resolved.path);
      if (!await file.exists()) return const Failure(NotFound(_codeNotFound));
      final size = resolved.descriptor.size;
      if (size <= 0) return const Failure(CouldNotExecute(_codeCorrupt));
      if (size > artifactMaxBytes) {
        return const Failure(InvalidOperation(_codeInvalidSize));
      }

      final transferId = _transferId('get');
      final handle = DownloadHandle(
        transferId: transferId,
        descriptor: resolved.descriptor,
        totalChunks: (size + artifactChunkSize - 1) ~/ artifactChunkSize,
      );
      _lease = _DownloadTransfer(
        id: transferId,
        path: resolved.path,
        descriptor: resolved.descriptor,
        totalChunks: handle.totalChunks,
      );
      return Success(handle);
    } catch (error) {
      return Failure(CouldNotExecute(_codeReadFailed, details: _detail(error)));
    } finally {
      _reserving = false;
    }
  }

  @override
  Future<Result<List<int>>> readChunk(String transferId, int index) async {
    final lease = _lease;
    if (lease is! _DownloadTransfer || lease.id != transferId) {
      return const Failure(NotFound(_codeNotFound));
    }
    if (index < 0 || index >= lease.totalChunks) {
      return const Failure(InvalidOperation(_codeBadIndex));
    }

    final offset = index * artifactChunkSize;
    final length = min(artifactChunkSize, lease.descriptor.size - offset);
    try {
      final file = File(lease.path);
      if (!await file.exists()) return const Failure(NotFound(_codeNotFound));
      final handle = await file.open();
      try {
        await handle.setPosition(offset);
        final bytes = await handle.read(length);
        if (bytes.length != length) {
          return const Failure(CouldNotExecute(_codeReadFailed));
        }
        return Success(bytes);
      } finally {
        await handle.close();
      }
    } catch (error) {
      return Failure(CouldNotExecute(_codeReadFailed, details: _detail(error)));
    }
  }

  @override
  Future<Result<UploadHandle>> beginUpload({
    required String name,
    required int size,
    required String sha256,
  }) async {
    final safeName = _safeBundleName(name);
    if (safeName == null) {
      return const Failure(InvalidOperation(_codeInvalidName));
    }
    if (size < 0 || size > artifactMaxBytes) {
      return const Failure(InvalidOperation(_codeInvalidSize));
    }
    final expectedSha = sha256.trim().toLowerCase();
    if (!RegExp(r'^[0-9a-f]{64}$').hasMatch(expectedSha)) {
      return const Failure(InvalidOperation(_codeInvalidSha));
    }
    if (_busy) return const Failure(InvalidOperation(_codeBusy));

    _reserving = true;
    String? partialPath;
    try {
      final paths = await _files.prepare();
      final transferId = _transferId('put');
      final artifactId = _transferId('incoming');
      partialPath = '${paths.workPath}/$transferId.part';
      final partial = File(partialPath);
      await partial.create(recursive: true);
      await _files.chmod0600(partialPath);

      _lease = _UploadTransfer(
        id: transferId,
        artifactId: artifactId,
        name: safeName,
        partialPath: partialPath,
        expectedSize: size,
        expectedSha: expectedSha,
        written: 0,
        nextIndex: 0,
      );
      return Success(
        UploadHandle(transferId: transferId, artifactId: artifactId),
      );
    } catch (error) {
      if (partialPath != null) await _deleteQuietly(partialPath);
      return Failure(
        CouldNotExecute(_codePrepareFailed, details: _detail(error)),
      );
    } finally {
      _reserving = false;
    }
  }

  @override
  Future<Result<void>> appendChunk(
    String transferId,
    int index,
    List<int> bytes,
  ) async {
    final lease = _lease;
    if (lease is! _UploadTransfer || lease.id != transferId) {
      return const Failure(NotFound(_codeNotFound));
    }
    if (index != lease.nextIndex) {
      return const Failure(InvalidOperation(_codeBadIndex));
    }
    if (bytes.isEmpty || bytes.length > artifactChunkSize) {
      return const Failure(InvalidOperation(_codeInvalidChunk));
    }
    final remaining = lease.expectedSize - lease.written;
    if (bytes.length > remaining) {
      return const Failure(InvalidOperation(_codeSizeMismatch));
    }
    if (bytes.length < artifactChunkSize && bytes.length != remaining) {
      return const Failure(InvalidOperation(_codeInvalidChunk));
    }

    try {
      final partial = File(lease.partialPath);
      if (!await partial.exists()) {
        return const Failure(NotFound(_codeNotFound));
      }
      final handle = await partial.open(mode: FileMode.append);
      try {
        await handle.writeFrom(bytes);
        await handle.flush();
      } finally {
        await handle.close();
      }
      lease.written += bytes.length;
      lease.nextIndex += 1;
      return const Success<void>(null);
    } catch (error) {
      return Failure(
        CouldNotExecute(_codeWriteFailed, details: _detail(error)),
      );
    }
  }

  @override
  Future<Result<ArtifactDescriptor>> finishUpload(String transferId) async {
    final lease = _lease;
    if (lease is! _UploadTransfer || lease.id != transferId) {
      return const Failure(NotFound(_codeNotFound));
    }
    // Se suelta el lease antes de tocar el disco: un fallo de verificación no
    // puede dejar la transferencia bloqueada.
    _lease = null;

    final partial = File(lease.partialPath);
    try {
      if (!await partial.exists()) {
        return const Failure(NotFound(_codeNotFound));
      }
      final actualSize = await partial.length();
      if (actualSize != lease.expectedSize) {
        await _deleteQuietly(lease.partialPath);
        return const Failure(CouldNotExecute(_codeCorrupt));
      }
      final actualSha = await _digestFile(partial);
      if (actualSha != lease.expectedSha) {
        await _deleteQuietly(lease.partialPath);
        return const Failure(CouldNotExecute(_codeCorrupt));
      }

      final targetPath = await _uniqueIncomingPath(lease.name);
      final target = File(targetPath);
      await target.parent.create(recursive: true);
      await partial.rename(targetPath);
      await _files.chmod0600(targetPath);

      final finalName = _baseName(targetPath);
      final now = DateTime.now().toUtc();
      final descriptor = ArtifactDescriptor(
        id: lease.artifactId,
        name: finalName,
        size: actualSize,
        sha256: actualSha,
        createdAt: now,
        direction: SharingBundleDirection.import,
      );
      final bundle = SharingBundle(
        id: lease.artifactId,
        bundleId: lease.artifactId,
        createdAt: now,
        direction: SharingBundleDirection.import,
        status: SharingBundleStatus.ready,
        path: targetPath,
        sizeBytes: actualSize,
        importedAt: now,
      );
      final saved = await _bundles.save(SaveBundleCommand(bundle: bundle));
      final error = saved.errorOrNull;
      if (error != null) {
        await _deleteQuietly(targetPath);
        return Failure(error);
      }
      return Success(descriptor);
    } catch (error) {
      await _deleteQuietly(lease.partialPath);
      return Failure(
        CouldNotExecute(_codeRegisterFailed, details: _detail(error)),
      );
    }
  }

  @override
  Future<Result<void>> abort(String transferId) async {
    final lease = _lease;
    if (lease == null || lease.id != transferId) {
      return const Success<void>(null);
    }
    _lease = null;
    if (lease is _UploadTransfer) {
      await _deleteQuietly(lease.partialPath);
    }
    return const Success<void>(null);
  }

  /// Inventario combinado: documentos del historial (export/import) y archivos
  /// `.ddshare` sueltos en `bundles/` que todavía no tienen documento.
  Future<Result<List<_ResolvedArtifact>>> _inventory() async {
    try {
      final paths = await _files.prepare();
      final stored = await _bundles.findAll(const FindAllBundlesQuery());
      if (stored is Failure<List<SharingBundle>>) {
        return Failure(stored.error);
      }

      final byId = <String, _ResolvedArtifact>{};
      final knownPaths = <String>{};
      for (final bundle in (stored as Success<List<SharingBundle>>).value) {
        final rawPath = bundle.path;
        if (rawPath == null || rawPath.trim().isEmpty) continue;
        final file = File(rawPath);
        final stat = await file.stat();
        if (stat.type != FileSystemEntityType.file) continue;
        if (stat.size <= 0 || stat.size > artifactMaxBytes) continue;
        final id = bundle.id.trim();
        if (id.isEmpty || byId.containsKey(id)) continue;
        byId[id] = _ResolvedArtifact(
          descriptor: ArtifactDescriptor(
            id: id,
            name: _baseName(rawPath),
            size: stat.size,
            sha256: await _digestFor(file, stat),
            createdAt: bundle.createdAt,
            direction: bundle.direction,
          ),
          path: rawPath,
        );
        knownPaths.add(file.absolute.path);
      }

      final directory = Directory(paths.bundlesPath);
      if (await directory.exists()) {
        await for (final entity in directory.list(followLinks: false)) {
          if (entity is! File) continue;
          if (!entity.path.toLowerCase().endsWith('.ddshare')) continue;
          if (knownPaths.contains(entity.absolute.path)) continue;
          final stat = await entity.stat();
          if (stat.size <= 0 || stat.size > artifactMaxBytes) continue;
          final name = _baseName(entity.path);
          if (byId.containsKey(name)) continue;
          byId[name] = _ResolvedArtifact(
            descriptor: ArtifactDescriptor(
              id: name,
              name: name,
              size: stat.size,
              sha256: await _digestFor(entity, stat),
              createdAt: stat.modified,
              direction: SharingBundleDirection.export,
            ),
            path: entity.path,
          );
        }
      }

      final items = byId.values.toList()
        ..sort((a, b) {
          final byDate = b.descriptor.createdAt.compareTo(
            a.descriptor.createdAt,
          );
          return byDate != 0
              ? byDate
              : a.descriptor.id.compareTo(b.descriptor.id);
        });
      return Success(items);
    } catch (error) {
      return Failure(CouldNotExecute(_codeListFailed, details: _detail(error)));
    }
  }

  Future<String> _digestFor(File file, FileStat stat) async {
    final digest = _digests[file.path];
    final modified = stat.modified.microsecondsSinceEpoch;
    if (digest != null &&
        digest.size == stat.size &&
        digest.modified == modified) {
      return digest.sha256;
    }
    final sha256 = await _digestFile(file);
    if (_digests.length >= 64) _digests.clear();
    _digests[file.path] = _CachedDigest(stat.size, modified, sha256);
    return sha256;
  }

  Future<String> _digestFile(File file) async {
    final hash = arc.Sha256();
    await for (final chunk in file.openRead()) {
      final bytes = chunk is Uint8List ? chunk : Uint8List.fromList(chunk);
      hash.update(bytes, 0, bytes.length);
    }
    return _hex(hash.digest());
  }

  Future<String> _uniqueIncomingPath(String name) async {
    await _files.prepare();
    final safeName = _safeBundleName(name) ?? 'bundle.ddshare';
    var candidate = _files.incomingPath(safeName);
    if (!await File(candidate).exists()) return candidate;

    final dot = safeName.lastIndexOf('.');
    final stem = dot > 0 ? safeName.substring(0, dot) : safeName;
    final ext = dot > 0 ? safeName.substring(dot) : '';
    for (var attempt = 0; attempt < 32; attempt++) {
      candidate = _files.incomingPath('${stem}_${_shortSuffix()}$ext');
      if (!await File(candidate).exists()) return candidate;
    }
    throw FileSystemException('incoming name exhausted', safeName);
  }

  /// Sanea un nombre de archivo: solo el último segmento, sin `..` y con
  /// extensión `.ddshare`. Devuelve `null` si no queda nada utilizable.
  static String? _safeBundleName(String raw) {
    final base = raw.split(RegExp(r'[/\\]')).last.trim();
    var cleaned = base
        .replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_')
        .replaceAll('..', '_');
    if (cleaned.isEmpty || cleaned == '.' || cleaned == '_') {
      cleaned = 'bundle';
    }
    if (!cleaned.toLowerCase().endsWith('.ddshare')) {
      cleaned = '$cleaned.ddshare';
    }
    if (cleaned.toLowerCase() == '.ddshare') cleaned = 'bundle.ddshare';
    if (cleaned.length > 180) {
      final stem = cleaned.substring(0, cleaned.length - 8);
      cleaned = '${stem.substring(0, 160)}.ddshare';
    }
    return cleaned;
  }

  static String _baseName(String path) {
    final base = path.split(RegExp(r'[/\\]')).last.trim();
    return base.isEmpty ? 'bundle.ddshare' : base;
  }

  static String _transferId(String prefix) =>
      '$prefix-${DateTime.now().microsecondsSinceEpoch}-'
      '${_random.nextInt(0x7fffffff)}';

  static String _shortSuffix() =>
      '${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}'
      '${_random.nextInt(0xffff).toRadixString(36)}';

  static String _hex(List<int> bytes) {
    final buffer = StringBuffer();
    for (final byte in bytes) {
      buffer.write(byte.toRadixString(16).padLeft(2, '0'));
    }
    return buffer.toString();
  }

  static String _detail(Object error) {
    if (error is FileSystemException) {
      final message = error.message.trim();
      return message.isEmpty ? error.runtimeType.toString() : message;
    }
    return error.runtimeType.toString();
  }

  static Future<void> _deleteQuietly(String path) async {
    try {
      final file = File(path);
      if (await file.exists()) await file.delete();
    } catch (_) {
      // Limpieza best-effort: el resultado del servicio ya está decidido.
    }
  }
}

sealed class _Transfer {
  const _Transfer({required this.id});

  final String id;
}

final class _DownloadTransfer extends _Transfer {
  const _DownloadTransfer({
    required super.id,
    required this.path,
    required this.descriptor,
    required this.totalChunks,
  });

  final String path;
  final ArtifactDescriptor descriptor;
  final int totalChunks;
}

final class _UploadTransfer extends _Transfer {
  _UploadTransfer({
    required super.id,
    required this.artifactId,
    required this.name,
    required this.partialPath,
    required this.expectedSize,
    required this.expectedSha,
    required this.written,
    required this.nextIndex,
  });

  final String artifactId;
  final String name;
  final String partialPath;
  final int expectedSize;
  final String expectedSha;
  int written;
  int nextIndex;
}

final class _ResolvedArtifact {
  const _ResolvedArtifact({required this.descriptor, required this.path});

  final ArtifactDescriptor descriptor;
  final String path;
}

final class _CachedDigest {
  const _CachedDigest(this.size, this.modified, this.sha256);

  final int size;
  final int modified;
  final String sha256;
}
