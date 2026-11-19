import 'dart:io';

import 'package:path_provider/path_provider.dart';

import 'package:dry_devil/integrations/sharing/i_sharing_files.dart';

/// Aplica un modo POSIX a [path]. Inyectable para tests que no verifican
/// permisos, igual que en `BettercapCapletStore`.
typedef SharingModeSetter = Future<void> Function(String path, String mode);

/// [ISharingFiles] respaldado por el directorio de soporte de la aplicación.
///
/// Los tests no tienen el plugin de `path_provider`, así que la integración cae
/// en [Directory.systemTemp]; el resolver inyectable mantiene los tests
/// aislados en directorios temporales propios.
final class SharingFiles implements ISharingFiles {
  SharingFiles({
    Future<Directory> Function()? directoryResolver,
    SharingModeSetter? setMode,
  }) : _directoryResolver = directoryResolver,
       _setMode = setMode ?? _chmod;

  final Future<Directory> Function()? _directoryResolver;
  final SharingModeSetter _setMode;

  SharingPaths? _prepared;
  Future<SharingPaths>? _preparing;

  @override
  Future<SharingPaths> prepare() {
    final prepared = _prepared;
    if (prepared != null) return Future.value(prepared);
    return _preparing ??= _prepare();
  }

  Future<SharingPaths> _prepare() async {
    final root = await _root();
    final bundles = Directory('${root.path}/bundles');
    final incoming = Directory('${root.path}/incoming');
    final work = Directory('${root.path}/work');
    for (final directory in [root, bundles, incoming, work]) {
      await directory.create(recursive: true);
      await _setMode(directory.path, '700');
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
      '${_prepared?.bundlesPath ?? _fallback('bundles')}/${_safeName(fileName)}';

  @override
  String incomingPath(String fileName) =>
      '${_prepared?.incomingPath ?? _fallback('incoming')}/'
      '${_safeName(fileName)}';

  @override
  Future<void> copyInto(File source, String destPath) async {
    final destination = File(destPath);
    await destination.parent.create(recursive: true);
    await source.openRead().pipe(destination.openWrite());
    await chmod0600(destPath);
  }

  @override
  Future<void> chmod0600(String path) => _setMode(path, '600');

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
  Future<bool> exists(String path) => File(path).exists();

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

  Future<Directory> _root() async {
    Directory base;
    try {
      base = await (_directoryResolver ?? getApplicationSupportDirectory)();
    } catch (_) {
      base = Directory.systemTemp;
    }
    final root = Directory('${base.path}/dry_devil/sharing');
    await root.create(recursive: true);
    return root;
  }

  String _fallback(String child) =>
      '${Directory.systemTemp.path}/dry_devil/sharing/$child';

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
