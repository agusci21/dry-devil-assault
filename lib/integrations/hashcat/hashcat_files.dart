import 'dart:io';

import 'package:path_provider/path_provider.dart';

import 'package:dry_devil/integrations/hashcat/i_hashcat_files.dart';

/// [IHashcatFiles] respaldado por el directorio de soporte de la aplicación.
///
/// Los tests no tienen el plugin de path_provider, así que la integración cae
/// en [Directory.systemTemp]; el resolver inyectable mantiene los tests
/// aislados en directorios temporales propios.
final class HashcatFiles implements IHashcatFiles {
  const HashcatFiles({Future<Directory> Function()? directoryResolver})
    : _directoryResolver = directoryResolver;

  final Future<Directory> Function()? _directoryResolver;

  @override
  Future<HashcatJobPaths> prepare(String jobId) async {
    final safeId = _safeId(jobId);
    final root = await _root();
    final directory = Directory('${root.path}/jobs/$safeId');
    await directory.create(recursive: true);
    return HashcatJobPaths(
      jobId: safeId,
      directoryPath: directory.path,
      restoreFilePath: '${directory.path}/restore',
      potfilePath: '${directory.path}/hashcat.potfile',
      outfilePath: '${directory.path}/found.txt',
      ssidWordlistPath: '${directory.path}/ssid_candidates.txt',
      logPath: '${directory.path}/hashcat.log',
    );
  }

  @override
  Future<Directory> resourcesRoot() async {
    final root = await _root();
    final resources = Directory('${root.path}/resources');
    await resources.create(recursive: true);
    return resources;
  }

  @override
  Future<bool> exists(String path) => File(path).exists();

  @override
  Future<String> readText(String path) async {
    final file = File(path);
    if (!await file.exists()) return '';
    return file.readAsString();
  }

  @override
  Future<void> writeText(String path, String content) async {
    final file = File(path);
    await file.parent.create(recursive: true);
    await file.writeAsString(content, flush: true);
  }

  @override
  Future<void> deleteJob(String jobId) async {
    final root = await _root();
    final directory = Directory('${root.path}/jobs/${_safeId(jobId)}');
    if (await directory.exists()) await directory.delete(recursive: true);
  }

  Future<Directory> _root() async {
    Directory base;
    try {
      base = await (_directoryResolver ?? getApplicationSupportDirectory)();
    } catch (_) {
      base = Directory.systemTemp;
    }
    final root = Directory('${base.path}/dry_devil/hashcat');
    await root.create(recursive: true);
    return root;
  }

  String _safeId(String value) =>
      value.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
}
