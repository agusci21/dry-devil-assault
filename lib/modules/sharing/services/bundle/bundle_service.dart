import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:archive/archive_io.dart' as arc;
import 'package:cryptography/cryptography.dart' as crypto;

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/integrations/sharing/i_sharing_files.dart';
import 'package:dry_devil/modules/sharing/domain/bundle_envelope.dart';
import 'package:dry_devil/modules/sharing/entities/sharing_bundle.dart';
import 'package:dry_devil/modules/sharing/entities/sharing_json.dart';
import 'package:dry_devil/modules/sharing/entities/sharing_manifest.dart';
import 'package:dry_devil/modules/sharing/services/bundle/i_bundle_service.dart';
import 'package:dry_devil/modules/sharing/services/bundle/input_output/compose_bundle/compose_bundle_input.dart';
import 'package:dry_devil/modules/sharing/services/bundle/input_output/compose_bundle/compose_bundle_output.dart';
import 'package:dry_devil/modules/sharing/services/bundle/input_output/read_bundle/read_bundle_input.dart';
import 'package:dry_devil/modules/sharing/services/bundle/input_output/read_bundle/read_bundle_output.dart';

const String _codePassphraseRequired = 'sharing_passphrase_required';
const String _codeDecryptFailed = 'sharing_decrypt_failed';
const String _codeUnsupported = 'sharing_schema_unsupported';
const String _codeCorrupt = 'sharing_bundle_corrupt';
const String _codeTooLarge = 'sharing_bundle_too_large';
const String _codeNotFound = 'sharing_bundle_not_found';
const String _codeArtifactMissing = 'sharing_artifact_missing';
const String _codeExportFailed = 'sharing_export_failed';
const String _codeConflict = 'sharing_bundle_conflict';
const String _codeManifestInvalid = 'sharing_manifest_invalid';

/// Tamaño máximo del `.ddshare` completo, cabecera incluida.
const int _maxBundleBytes = 64 * 1024 * 1024;

/// Tamaño máximo de los documentos JSON internos (`manifest`/`results`).
const int _maxDocumentBytes = 1024 * 1024;

/// Cota defensiva de iteraciones PBKDF2 leídas de un paquete no confiable.
const int _maxKdfIterations = 2000000;

/// `IBundleService` implementation backed by `archive` and `cryptography`.
///
/// El envelope (`bundle_envelope.dart`) es puro; este servicio hace el I/O,
/// calcula digests, escribe el ZIP y aplica AES-256-GCM. No conoce Hive ni
/// decide el flujo de negocio.
final class BundleService implements IBundleService {
  BundleService({required ISharingFiles files}) : _files = files;

  final ISharingFiles _files;

  static final Random _random = Random();

  @override
  Future<ComposeBundleOutput> compose(ComposeBundleInput input) async {
    final passphrase = input.passphrase?.trim() ?? '';
    if (input.encrypt && passphrase.isEmpty) {
      return const ComposeBundleFailed(
        InvalidOperation(_codePassphraseRequired),
      );
    }

    File? zipFile;
    try {
      final destinationPath = input.destinationPath.trim();
      if (destinationPath.isEmpty) {
        return const ComposeBundleFailed(CouldNotExecute(_codeExportFailed));
      }

      final paths = await _files.prepare();
      final entries = <SharingArtifactEntry>[];
      final sourcesByPath = <String, File>{};
      final ids = <String>{};
      for (final source in input.sources) {
        final id = source.id.trim();
        if (id.isEmpty) {
          return const ComposeBundleFailed(
            InvalidOperation(_codeManifestInvalid),
          );
        }
        if (!ids.add(id)) {
          return const ComposeBundleFailed(InvalidOperation(_codeConflict));
        }
        final file = File(source.filePath);
        if (!await file.exists()) {
          return const ComposeBundleFailed(NotFound(_codeArtifactMissing));
        }
        final digest = await _digestFile(file);
        final ext = _safeExt(source.ext);
        final path = 'artifacts/${digest.sha256}${ext.isEmpty ? '' : '.$ext'}';
        entries.add(
          SharingArtifactEntry(
            id: id,
            path: path,
            role: _artifactRole(source.role),
            sha256: digest.sha256,
            size: digest.size,
            ext: ext,
          ),
        );
        // Dos fuentes con el mismo digest y extensión comparten el mismo
        // archivo del ZIP; se escribe una sola vez.
        sourcesByPath[path] = file;
      }

      final manifest = _withEntries(input.manifest, entries);
      final zipPath = _workFile(paths.workPath, 'bundle', 'zip');
      zipFile = File(zipPath);
      await _writeZip(
        zipPath: zipPath,
        manifest: manifest,
        sources: sourcesByPath,
        results: input.manifest.results,
      );

      final zipSize = await zipFile.length();
      final encrypted = input.encrypt;
      final frameCount = encrypted
          ? (zipSize + BundleEnvelopeHeader.chunkSize - 1) ~/
                BundleEnvelopeHeader.chunkSize
          : 0;
      final predictedSize =
          BundleEnvelopeHeader.headerLength +
          zipSize +
          frameCount *
              (BundleEnvelopeHeader.frameLengthBytes +
                  BundleEnvelopeHeader.tagLength);
      if (predictedSize > _maxBundleBytes) {
        return const ComposeBundleFailed(InvalidOperation(_codeTooLarge));
      }

      final destination = File(destinationPath);
      await destination.parent.create(recursive: true);
      final envelopeTempPath = '$destinationPath.part-${_suffix()}';
      final envelopeTemp = File(envelopeTempPath);
      try {
        if (encrypted) {
          await _writeEncrypted(
            zipFile: zipFile,
            destination: envelopeTempPath,
            passphrase: passphrase,
            zipSize: zipSize,
          );
        } else {
          await _writePlain(
            zipFile: zipFile,
            destination: envelopeTempPath,
            zipSize: zipSize,
          );
        }
        // Se aplica el modo antes del rename: el destino nunca queda con los
        // permisos del umask.
        await _files.chmod0600(envelopeTempPath);
        await envelopeTemp.rename(destinationPath);
      } finally {
        await _deleteQuietly(envelopeTemp);
      }

      final sizeBytes = await destination.length();
      if (sizeBytes > _maxBundleBytes) {
        await _deleteQuietly(destination);
        return const ComposeBundleFailed(InvalidOperation(_codeTooLarge));
      }

      final bundle = SharingBundle(
        id: manifest.bundleId,
        bundleId: manifest.bundleId,
        createdAt: manifest.createdAt,
        direction: SharingBundleDirection.export,
        status: SharingBundleStatus.ready,
        path: destinationPath,
        sizeBytes: sizeBytes,
        captureCount: manifest.captures.length,
        entryCount: entries.length,
        resultCount: manifest.results.length,
        manifest: manifest,
      );
      return ComposeBundleSuccess(
        bundle: bundle,
        path: destinationPath,
        entries: entries,
      );
    } catch (error) {
      return ComposeBundleFailed(
        CouldNotExecute(_codeExportFailed, details: _detail(error)),
      );
    } finally {
      await _deleteQuietly(zipFile);
    }
  }

  @override
  Future<ReadBundleOutput> read(ReadBundleInput input) async {
    File? zipFile;
    Directory? staging;
    arc.Archive? archive;
    String? extractDir;
    var createdExtractDir = false;
    var published = false;
    final movedPaths = <String>[];
    try {
      final source = File(input.path);
      if (!await source.exists()) {
        return const ReadBundleFailed(NotFound(_codeNotFound));
      }
      final fileLength = await source.length();
      if (fileLength > _maxBundleBytes) {
        return const ReadBundleFailed(InvalidOperation(_codeTooLarge));
      }
      if (fileLength <= BundleEnvelopeHeader.headerLength) {
        return const ReadBundleFailed(CouldNotExecute(_codeCorrupt));
      }

      final headerBytes = await _readAt(
        source,
        0,
        BundleEnvelopeHeader.headerLength,
      );
      final parsed = BundleEnvelopeHeader.parse(headerBytes);
      if (parsed is BundleEnvelopeInvalid) {
        return ReadBundleFailed(
          parsed.code == _codeUnsupported
              ? const InvalidOperation(_codeUnsupported)
              : const CouldNotExecute(_codeCorrupt),
        );
      }
      final header = (parsed as BundleEnvelopeParsed).header;
      if (header.iterations > _maxKdfIterations) {
        return const ReadBundleFailed(InvalidOperation(_codeUnsupported));
      }
      if (fileLength !=
          BundleEnvelopeHeader.headerLength + header.cipherLength) {
        return const ReadBundleFailed(CouldNotExecute(_codeCorrupt));
      }

      final paths = await _files.prepare();
      final zipPath = _workFile(paths.workPath, 'read', 'zip');
      zipFile = File(zipPath);

      if (header.isEncrypted) {
        final passphrase = input.passphrase?.trim() ?? '';
        if (passphrase.isEmpty) {
          return const ReadBundleFailed(
            InvalidOperation(_codePassphraseRequired),
          );
        }
        await _decryptBody(
          source: source,
          header: header,
          headerBytes: headerBytes,
          passphrase: passphrase,
          destination: zipPath,
        );
      } else {
        await _copyBody(
          source: source,
          offset: BundleEnvelopeHeader.headerLength,
          length: header.cipherLength,
          destination: zipPath,
        );
      }

      archive = _decodeArchive(zipPath);
      final files = _indexArchive(archive);

      final manifestEntry = files['manifest.json'];
      if (manifestEntry == null) {
        return const ReadBundleFailed(CouldNotExecute(_codeCorrupt));
      }
      final manifestBytes = _readDocument(manifestEntry);
      final manifestResult = SharingManifest.parse(
        jsonDecode(utf8.decode(manifestBytes)),
      );
      if (manifestResult is SharingManifestInvalid) {
        final error = manifestResult.error;
        if (error is InvalidOperation &&
            error.code == 'sharing_manifest_schema_unsupported') {
          return const ReadBundleFailed(InvalidOperation(_codeUnsupported));
        }
        return const ReadBundleFailed(CouldNotExecute(_codeCorrupt));
      }
      final manifest = (manifestResult as SharingManifestParsed).manifest;

      Uint8List? resultsBytes;
      var jsonResults = const <SharingResultEntry>[];
      final resultsEntry = files['results.json'];
      if (resultsEntry != null) {
        resultsBytes = _readDocument(resultsEntry);
        final parsedResults = _parseResults(resultsBytes);
        if (parsedResults is _ResultsInvalid) {
          return ReadBundleFailed(
            parsedResults.code == _codeUnsupported
                ? const InvalidOperation(_codeUnsupported)
                : const CouldNotExecute(_codeCorrupt),
          );
        }
        jsonResults = (parsedResults as _ResultsParsed).results;
      }
      final results = manifest.results.isNotEmpty
          ? manifest.results
          : jsonResults;

      final requestedDir = input.extractDir?.trim();
      final generatedDir = requestedDir == null || requestedDir.isEmpty;
      extractDir = generatedDir
          ? '$paths.workPath/${_safeSegment(manifest.bundleId)}'
          : Directory(requestedDir).absolute.path;
      createdExtractDir = generatedDir && !await Directory(extractDir).exists();
      await Directory(extractDir).create(recursive: true);

      staging = Directory('$extractDir/.staging-${_suffix()}');
      await staging.create(recursive: true);
      final stagingPath = staging.path;

      final manifestPath = '$stagingPath/manifest.json';
      await _writeBytes(manifestPath, manifestBytes);
      await _files.chmod0600(manifestPath);

      String? resultsPath;
      if (resultsBytes != null) {
        resultsPath = '$stagingPath/results.json';
        await _writeBytes(resultsPath, resultsBytes);
        await _files.chmod0600(resultsPath);
      }

      final artifacts = <ExtractedBundleArtifact>[];
      final artifactSizes = <String, int>{};
      final ids = <String>{};
      for (final entry in manifest.entries) {
        if (!ids.add(entry.id)) {
          return const ReadBundleFailed(CouldNotExecute(_codeCorrupt));
        }
        final canonical = _canonicalArtifactPath(entry);
        if (canonical == null) {
          return const ReadBundleFailed(CouldNotExecute(_codeCorrupt));
        }
        final archiveFile = files[canonical];
        if (archiveFile == null) {
          return const ReadBundleFailed(CouldNotExecute(_codeCorrupt));
        }
        final name = canonical.substring(_artifactPrefix.length);
        final filePath = '$extractDir/$canonical';
        final previousSize = artifactSizes[canonical];
        if (previousSize != null) {
          if (previousSize != entry.size) {
            return const ReadBundleFailed(CouldNotExecute(_codeCorrupt));
          }
          artifacts.add(
            ExtractedBundleArtifact(entry: entry, filePath: filePath),
          );
          continue;
        }

        final artifactStagingPath = '$stagingPath/$name';
        await _extractToFile(archiveFile, artifactStagingPath);
        final digest = await _digestFile(File(artifactStagingPath));
        if (digest.sha256 != entry.sha256.toLowerCase() ||
            digest.size != entry.size) {
          return const ReadBundleFailed(CouldNotExecute(_codeCorrupt));
        }
        await _files.chmod0600(artifactStagingPath);
        artifactSizes[canonical] = entry.size;
        artifacts.add(
          ExtractedBundleArtifact(entry: entry, filePath: filePath),
        );
      }

      final artifactsDir = Directory('$extractDir/artifacts');
      await artifactsDir.create(recursive: true);
      for (final canonical in artifactSizes.keys) {
        final name = canonical.substring(_artifactPrefix.length);
        final from = '$stagingPath/$name';
        final to = '$extractDir/$canonical';
        if (!await _moveFile(from, to)) {
          return const ReadBundleFailed(CouldNotExecute(_codeCorrupt));
        }
        movedPaths.add(to);
      }
      final manifestTarget = '$extractDir/manifest.json';
      if (!await _moveFile(manifestPath, manifestTarget)) {
        return const ReadBundleFailed(CouldNotExecute(_codeCorrupt));
      }
      movedPaths.add(manifestTarget);
      if (resultsPath != null) {
        final resultsTarget = '$extractDir/results.json';
        if (!await _moveFile(resultsPath, resultsTarget)) {
          return const ReadBundleFailed(CouldNotExecute(_codeCorrupt));
        }
        movedPaths.add(resultsTarget);
      }

      published = true;
      return ReadBundleSuccess(
        manifest: manifest,
        artifacts: artifacts,
        results: results,
        extractDir: extractDir,
      );
    } on crypto.SecretBoxAuthenticationError {
      return const ReadBundleFailed(CouldNotExecute(_codeDecryptFailed));
    } catch (error) {
      return ReadBundleFailed(
        CouldNotExecute(_codeCorrupt, details: _detail(error)),
      );
    } finally {
      await _closeArchive(archive);
      await _deleteQuietly(zipFile);
      if (staging != null) {
        await _deleteDirectoryQuietly(staging);
      }
      if (!published && extractDir != null) {
        await _rollbackExtraction(
          extractDir: extractDir,
          removeDirectory: createdExtractDir,
          files: movedPaths,
        );
      }
    }
  }

  Future<void> _writeZip({
    required String zipPath,
    required SharingManifest manifest,
    required Map<String, File> sources,
    required List<SharingResultEntry> results,
  }) async {
    final encoder = arc.ZipFileEncoder();
    var closed = false;
    try {
      encoder.create(zipPath, level: arc.ZipFileEncoder.gzip);
      final manifestFile = arc.ArchiveFile.string(
        'manifest.json',
        jsonEncode(manifest.toMap()),
      )..mode = 0x180;
      encoder.addArchiveFile(manifestFile);
      final resultsFile = arc.ArchiveFile.string(
        'results.json',
        jsonEncode({
          'schemaVersion': SharingManifest.schemaVersion,
          'results': [for (final result in results) result.toMap()],
        }),
      )..mode = 0x180;
      encoder.addArchiveFile(resultsFile);
      for (final item in sources.entries) {
        await encoder.addFile(item.value, item.key, arc.ZipFileEncoder.gzip);
      }
      await encoder.close();
      closed = true;
    } finally {
      if (!closed) {
        try {
          await encoder.close();
        } catch (_) {
          // El ZIP parcial se descarta en `compose`.
        }
      }
    }
  }

  Future<void> _writePlain({
    required File zipFile,
    required String destination,
    required int zipSize,
  }) async {
    final header = BundleEnvelopeHeader.plain(cipherLength: zipSize);
    final sink = File(destination).openWrite();
    try {
      sink.add(header.encode());
      await zipFile.openRead().forEach(sink.add);
    } finally {
      await sink.flush();
      await sink.close();
    }
  }

  Future<void> _writeEncrypted({
    required File zipFile,
    required String destination,
    required String passphrase,
    required int zipSize,
  }) async {
    final frameCount =
        (zipSize + BundleEnvelopeHeader.chunkSize - 1) ~/
        BundleEnvelopeHeader.chunkSize;
    final cipherLength =
        zipSize +
        frameCount *
            (BundleEnvelopeHeader.frameLengthBytes +
                BundleEnvelopeHeader.tagLength);
    final header = BundleEnvelopeHeader.encrypted(
      cipherLength: cipherLength,
      salt: _randomBytes(BundleEnvelopeHeader.saltLength),
      nonceBase: _randomBytes(BundleEnvelopeHeader.nonceBaseLength),
    );
    final headerBytes = header.encode();
    final key = await crypto.Pbkdf2.hmacSha256(
      iterations: header.iterations,
      bits: 256,
    ).deriveKeyFromPassword(password: passphrase, nonce: header.salt);
    final algorithm = crypto.AesGcm.with256bits();
    final input = await zipFile.open();
    final sink = File(destination).openWrite();
    try {
      sink.add(headerBytes);
      var index = 0;
      while (true) {
        final chunk = await input.read(BundleEnvelopeHeader.chunkSize);
        if (chunk.isEmpty) break;
        final box = await algorithm.encrypt(
          chunk,
          secretKey: key,
          nonce: header.nonceFor(index),
          aad: BundleEnvelopeHeader.aadFor(headerBytes, index),
        );
        final tag = box.mac.bytes;
        final frameLength = box.cipherText.length + tag.length;
        final lengthBytes = Uint8List(BundleEnvelopeHeader.frameLengthBytes);
        ByteData.sublistView(lengthBytes).setUint32(0, frameLength, Endian.big);
        sink.add(lengthBytes);
        sink.add(box.cipherText);
        sink.add(tag);
        index++;
      }
      if (index != frameCount) {
        throw const FormatException('unexpected frame count');
      }
    } finally {
      await input.close();
      await sink.flush();
      await sink.close();
    }
  }

  Future<void> _decryptBody({
    required File source,
    required BundleEnvelopeHeader header,
    required List<int> headerBytes,
    required String passphrase,
    required String destination,
  }) async {
    final key = await crypto.Pbkdf2.hmacSha256(
      iterations: header.iterations,
      bits: 256,
    ).deriveKeyFromPassword(password: passphrase, nonce: header.salt);
    final algorithm = crypto.AesGcm.with256bits();
    final input = await source.open();
    final sink = File(destination).openWrite();
    try {
      await input.setPosition(BundleEnvelopeHeader.headerLength);
      var remaining = header.cipherLength;
      var index = 0;
      while (remaining > 0) {
        const minimumFrame =
            BundleEnvelopeHeader.frameLengthBytes +
            BundleEnvelopeHeader.tagLength +
            1;
        if (remaining < minimumFrame) {
          throw const FormatException('truncated frame');
        }
        final lengthBytes = await input.read(
          BundleEnvelopeHeader.frameLengthBytes,
        );
        if (lengthBytes.length != BundleEnvelopeHeader.frameLengthBytes) {
          throw const FormatException('truncated frame');
        }
        final payloadLength = ByteData.sublistView(lengthBytes)
            .getUint32(0, Endian.big);
        const maxPayload =
            BundleEnvelopeHeader.chunkSize + BundleEnvelopeHeader.tagLength;
        if (payloadLength <= BundleEnvelopeHeader.tagLength ||
            payloadLength > maxPayload) {
          throw const FormatException('invalid frame length');
        }
        if (payloadLength + BundleEnvelopeHeader.frameLengthBytes > remaining) {
          throw const FormatException('frame exceeds body');
        }
        final payload = await input.read(payloadLength);
        if (payload.length != payloadLength) {
          throw const FormatException('truncated frame payload');
        }
        remaining -= BundleEnvelopeHeader.frameLengthBytes + payloadLength;

        final cipherText = payload.sublist(
          0,
          payloadLength - BundleEnvelopeHeader.tagLength,
        );
        if (remaining > 0 &&
            cipherText.length != BundleEnvelopeHeader.chunkSize) {
          throw const FormatException('short intermediate frame');
        }
        final tag = payload.sublist(
          payloadLength - BundleEnvelopeHeader.tagLength,
        );
        final clear = await algorithm.decrypt(
          crypto.SecretBox(
            cipherText,
            nonce: header.nonceFor(index),
            mac: crypto.Mac(tag),
          ),
          secretKey: key,
          aad: BundleEnvelopeHeader.aadFor(headerBytes, index),
        );
        sink.add(clear);
        index++;
      }
      if (index == 0) {
        throw const FormatException('empty body');
      }
    } finally {
      await input.close();
      await sink.flush();
      await sink.close();
    }
  }

  Future<void> _copyBody({
    required File source,
    required int offset,
    required int length,
    required String destination,
  }) async {
    final input = await source.open();
    final sink = File(destination).openWrite();
    try {
      await input.setPosition(offset);
      var remaining = length;
      while (remaining > 0) {
        final chunk = await input.read(
          min(remaining, BundleEnvelopeHeader.chunkSize),
        );
        if (chunk.isEmpty) {
          throw const FormatException('truncated body');
        }
        sink.add(chunk);
        remaining -= chunk.length;
      }
    } finally {
      await input.close();
      await sink.flush();
      await sink.close();
    }
  }

  arc.Archive _decodeArchive(String zipPath) {
    final input = arc.InputFileStream(zipPath);
    try {
      return arc.ZipDecoder().decodeStream(input, verify: true);
    } finally {
      input.closeSync();
    }
  }

  Map<String, arc.ArchiveFile> _indexArchive(arc.Archive archive) {
    final files = <String, arc.ArchiveFile>{};
    for (final file in archive.files) {
      if (!file.isFile) continue;
      final name = file.name;
      if (name.isEmpty ||
          name.startsWith('/') ||
          name.contains('\\') ||
          name.split('/').any((part) => part.isEmpty || part == '..')) {
        continue;
      }
      if (files.containsKey(name)) {
        throw const FormatException('duplicate archive entry');
      }
      files[name] = file;
    }
    return files;
  }

  Uint8List _readDocument(arc.ArchiveFile entry) {
    if (entry.size > _maxDocumentBytes) {
      throw const FormatException('document too large');
    }
    final bytes = entry.readBytes();
    if (bytes == null || bytes.length > _maxDocumentBytes) {
      throw const FormatException('document unreadable');
    }
    return bytes;
  }

  Future<void> _extractToFile(arc.ArchiveFile entry, String path) async {
    final output = arc.OutputFileStream(path);
    try {
      entry.writeContent(output);
    } finally {
      await output.close();
    }
  }

  _ResultsParse _parseResults(Uint8List bytes) {
    Object? decoded;
    try {
      decoded = jsonDecode(utf8.decode(bytes));
    } on FormatException {
      return const _ResultsInvalid(_codeCorrupt);
    }
    final map = sharingMap(decoded);
    if (map == null) return const _ResultsInvalid(_codeCorrupt);
    final version = sharingInt(map['schemaVersion']);
    if (version != null && version != SharingManifest.schemaVersion) {
      return const _ResultsInvalid(_codeUnsupported);
    }
    final raw = map['results'];
    if (raw == null) return const _ResultsParsed([]);
    if (raw is! List) return const _ResultsInvalid(_codeCorrupt);
    final results = <SharingResultEntry>[];
    for (final item in raw) {
      final entry = SharingResultEntry.fromMap(item);
      if (entry == null) return const _ResultsInvalid(_codeCorrupt);
      results.add(entry);
    }
    return _ResultsParsed(results);
  }

  /// Normaliza la ruta declarada por el manifest y exige que coincida con
  /// `artifacts/<sha256>.<ext>`.
  String? _canonicalArtifactPath(SharingArtifactEntry entry) {
    final sha256 = entry.sha256.trim().toLowerCase();
    if (!RegExp(r'^[0-9a-f]{64}$').hasMatch(sha256)) return null;
    final ext = _safeExt(entry.ext);
    final expected = '$_artifactPrefix$sha256${ext.isEmpty ? '' : '.$ext'}';
    return entry.path.trim() == expected ? expected : null;
  }

  SharingManifest _withEntries(
    SharingManifest manifest,
    List<SharingArtifactEntry> entries,
  ) {
    return SharingManifest(
      bundleId: manifest.bundleId,
      createdAt: manifest.createdAt,
      origin: manifest.origin,
      authorization: manifest.authorization,
      captures: manifest.captures,
      jobs: manifest.jobs,
      entries: List<SharingArtifactEntry>.unmodifiable(entries),
      results: manifest.results,
    );
  }

  Future<_FileDigest> _digestFile(File file) async {
    final hash = arc.Sha256();
    var size = 0;
    await for (final chunk in file.openRead()) {
      final bytes = chunk is Uint8List ? chunk : Uint8List.fromList(chunk);
      hash.update(bytes, 0, bytes.length);
      size += bytes.length;
    }
    return _FileDigest(_hex(hash.digest()), size);
  }

  Future<Uint8List> _readAt(File file, int offset, int length) async {
    final input = await file.open();
    try {
      await input.setPosition(offset);
      return await input.read(length);
    } finally {
      await input.close();
    }
  }

  Future<void> _writeBytes(String path, List<int> bytes) async {
    final file = File(path);
    await file.parent.create(recursive: true);
    await file.writeAsBytes(bytes, flush: true);
  }

  /// Mueve [from] a [to] sin pisar un archivo existente.
  ///
  /// Devuelve `false` si el destino ya existe; el llamador lo traduce a
  /// `sharing_bundle_corrupt` para no sobrescribir archivos del operador.
  Future<bool> _moveFile(String from, String to) async {
    final target = File(to);
    if (await target.exists()) return false;
    await target.parent.create(recursive: true);
    await File(from).rename(to);
    return true;
  }

  Future<void> _closeArchive(arc.Archive? archive) async {
    if (archive == null) return;
    for (final file in archive.files) {
      try {
        await file.close();
      } catch (_) {
        // Cerrar un handle ya cerrado no debe ocultar el resultado real.
      }
    }
  }

  Future<void> _deleteQuietly(File? file) async {
    if (file == null) return;
    try {
      if (await file.exists()) await file.delete();
    } catch (_) {
      // Limpieza best-effort: el resultado del servicio ya está decidido.
    }
  }

  Future<void> _deleteDirectoryQuietly(Directory directory) async {
    try {
      if (await directory.exists()) {
        await directory.delete(recursive: true);
      }
    } catch (_) {
      // Limpieza best-effort del staging.
    }
  }

  /// Deshace una extracción a medias para que un reintento no choque con los
  /// archivos que este intento ya movió.
  ///
  /// Solo borra el directorio cuando lo generó este servicio en esta llamada;
  /// si el operador pasó `extractDir` (o ya existía) se limita a sus archivos.
  Future<void> _rollbackExtraction({
    required String extractDir,
    required bool removeDirectory,
    required List<String> files,
  }) async {
    for (final path in files.reversed) {
      await _deleteQuietly(File(path));
    }
    if (removeDirectory) {
      await _deleteDirectoryQuietly(Directory(extractDir));
    }
  }

  String _workFile(String workPath, String prefix, String ext) {
    return '$workPath/$prefix-${_suffix()}.$ext';
  }

  static String _suffix() =>
      '${DateTime.now().microsecondsSinceEpoch}-${_random.nextInt(0x7fffffff)}';

  static Uint8List _randomBytes(int length) {
    final random = Random.secure();
    final bytes = Uint8List(length);
    for (var i = 0; i < length; i++) {
      bytes[i] = random.nextInt(256);
    }
    return bytes;
  }

  static String _hex(List<int> bytes) {
    final buffer = StringBuffer();
    for (final byte in bytes) {
      buffer.write(byte.toRadixString(16).padLeft(2, '0'));
    }
    return buffer.toString();
  }

  static String _safeExt(String raw) {
    final cleaned = raw.trim().toLowerCase().replaceAll(
      RegExp('[^a-z0-9]'),
      '',
    );
    return cleaned.length > 16 ? cleaned.substring(0, 16) : cleaned;
  }

  static String _safeSegment(String raw, {String fallback = 'bundle'}) {
    final cleaned = raw
        .trim()
        .replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_')
        .replaceAll('..', '_');
    return cleaned.isEmpty || cleaned == '.' ? fallback : cleaned;
  }

  static SharingArtifactRole _artifactRole(String raw) {
    final name = sharingName(raw);
    for (final role in SharingArtifactRole.values) {
      if (sharingName(role.name) == name) return role;
    }
    return SharingArtifactRole.report;
  }

  static String _detail(Object error) {
    if (error is FileSystemException) {
      final message = error.message.trim();
      return message.isEmpty ? error.runtimeType.toString() : message;
    }
    return error.runtimeType.toString();
  }
}

const String _artifactPrefix = 'artifacts/';

final class _FileDigest {
  const _FileDigest(this.sha256, this.size);

  final String sha256;
  final int size;
}

sealed class _ResultsParse {
  const _ResultsParse();
}

final class _ResultsParsed extends _ResultsParse {
  const _ResultsParsed(this.results);

  final List<SharingResultEntry> results;
}

final class _ResultsInvalid extends _ResultsParse {
  const _ResultsInvalid(this.code);

  final String code;
}
