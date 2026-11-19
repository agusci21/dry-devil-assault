// SPDX-License-Identifier: AGPL-3.0-or-later
//
// `ISharingFiles` puro sobre `dart:io`.
//
// Lo usa el daemon headless (`dart compile exe`), que no puede depender de
// Flutter ni de `path_provider`. La app sigue usando `SharingFiles`.
//
// Es el equivalente puro de `SharingFiles`: el llamador decide la raíz (por
// ejemplo `<dataDir>/sharing`) y esta integración crea `bundles/`, `incoming/`
// y `work/` con permisos `0700`.
import 'dart:io';

import 'package:dry_devil/integrations/sharing/i_sharing_files.dart';

/// [ISharingFiles] rooted at [rootPath], built only on `dart:io`.
final class DirectorySharingFiles implements ISharingFiles {
  DirectorySharingFiles({required this.rootPath});

  /// Raíz del intercambio; contiene `bundles/`, `incoming/` y `work/`.
  final String rootPath;

  SharingPaths? _prepared;
  Future<SharingPaths>? _preparing;

  @override
  Future<SharingPaths> prepare() {
    final prepared = _prepared;
    if (prepared != null) return Future.value(prepared);
    return _preparing ??= _prepare();
  }

  Future<SharingPaths> _prepare() async {
    final root = Directory(rootPath);
    await root.create(recursive: true);
    final bundles = Directory('${root.path}/bundles');
    final incoming = Directory('${root.path}/incoming');
    final work = Directory('${root.path}/work');
    for (final directory in [bundles, incoming, work]) {
      await directory.create(recursive: true);
      await _chmod(directory.path, '700');
    }
    final paths = SharingPaths(
      rootPath: root.path,
      bundlesPath: bundles.path,
      incomingPath: incoming.path,
      workPath: work.path,
    );
    _prepared = paths;
    return paths;
  }

  @override
  String bundlePath(String fileName) =>
      '${_prepared?.bundlesPath ?? '$rootPath/bundles'}/'
      '${_safeName(fileName)}';

  @override
  String incomingPath(String fileName) =>
      '${_prepared?.incomingPath ?? '$rootPath/incoming'}/'
      '${_safeName(fileName)}';

  @override
  Future<void> copyInto(File source, String destPath) async {
    final destination = File(destPath);
    await destination.parent.create(recursive: true);
    await source.openRead().pipe(destination.openWrite());
    await chmod0600(destPath);
  }

  @override
  Future<void> chmod0600(String path) => _chmod(path, '600');

  @override
  Future<List<SharingFileInfo>> listIncoming() async {
    final paths = await prepare();
    final files = <SharingFileInfo>[];
    await for (final entity in Directory(
      paths.incomingPath,
    ).list(followLinks: false)) {
      if (entity is! File) continue;
      final name = entity.path.split('/').last;
      if (!name.toLowerCase().endsWith('.ddshare')) continue;
      try {
        final stat = await entity.stat();
        files.add(
          SharingFileInfo(
            name: name,
            path: entity.path,
            size: stat.size,
            modifiedAt: stat.modified,
          ),
        );
      } catch (_) {
        // Un archivo que desaparece durante el listado se omite.
      }
    }
    return List<SharingFileInfo>.unmodifiable(files);
  }

  @override
  Future<bool> exists(String path) async {
    if (await Directory(path).exists()) return true;
    return File(path).exists();
  }

  @override
  Future<int> fileSize(String path) async {
    final file = File(path);
    if (!await file.exists()) return 0;
    try {
      return await file.length();
    } catch (_) {
      return 0;
    }
  }

  @override
  Future<void> deleteRecursive(String path) async {
    final directory = Directory(path);
    if (await directory.exists()) {
      await directory.delete(recursive: true);
      return;
    }
    final file = File(path);
    if (await file.exists()) {
      await file.delete();
    }
  }

  /// Deja solo el último segmento y reemplaza separadores, `..` y caracteres
  /// fuera del conjunto seguro. Nunca devuelve una ruta vacía.
  String _safeName(String fileName) {
    final base = fileName.split(RegExp(r'[/\\]')).last.trim();
    final cleaned = base.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
    final withoutTraversal = cleaned.replaceAll('..', '_');
    if (withoutTraversal.isEmpty ||
        withoutTraversal == '.' ||
        withoutTraversal == '_') {
      return 'unnamed';
    }
    return withoutTraversal;
  }

  static Future<void> _chmod(String path, String mode) async {
    final result = await Process.run('chmod', <String>[mode, path]);
    if (result.exitCode != 0) {
      throw FileSystemException('chmod $mode failed', path);
    }
  }
}
