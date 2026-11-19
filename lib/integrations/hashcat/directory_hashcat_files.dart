// SPDX-License-Identifier: AGPL-3.0-or-later
//
// `IHashcatFiles` puro sobre `dart:io`.
//
// Lo usa el daemon headless (`dart compile exe`), que no puede depender de
// Flutter ni de `path_provider`. El kiosco sigue usando `HashcatFiles`.
//
// Mantiene el mismo layout: `<rootPath>/jobs/<jobId>/...` y
// `<rootPath>/resources/`.
import 'dart:io';

import 'package:dry_devil/integrations/hashcat/i_hashcat_files.dart';

/// [IHashcatFiles] rooted at [rootPath], built only on `dart:io`.
final class DirectoryHashcatFiles implements IHashcatFiles {
  const DirectoryHashcatFiles({required this.rootPath});

  /// Raíz de artefactos de hashcat; contiene `jobs/` y `resources/`.
  final String rootPath;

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
    final root = Directory(rootPath);
    await root.create(recursive: true);
    return root;
  }

  String _safeId(String value) =>
      value.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
}
