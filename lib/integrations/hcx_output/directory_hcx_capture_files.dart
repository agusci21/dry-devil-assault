// SPDX-License-Identifier: AGPL-3.0-or-later
//
// `IHcxCaptureFiles` puro sobre `dart:io`.
//
// Lo usa el daemon headless (`dart compile exe`), que no puede depender de
// Flutter ni de `path_provider`. El kiosco sigue usando `HcxCaptureFiles`.
//
// Es el equivalente puro-`dart:io` de `HcxCaptureFiles`: comparte con la app la
// carpeta `handshakes/captures/` para que las capturas tomadas por Bluetooth
// sean persistentes y visibles desde la UI, en vez de quedar en un `tmp/` que
// el sistema puede limpiar.
import 'dart:io';

import 'package:dry_devil/integrations/hcx_output/i_hcx_capture_files.dart';

/// `IHcxCaptureFiles` rooted at [rootPath], built only on `dart:io`.
final class DirectoryHcxCaptureFiles implements IHcxCaptureFiles {
  const DirectoryHcxCaptureFiles({required this.rootPath});

  final String rootPath;

  @override
  Future<HcxCaptureFilesPaths> prepare(String captureId) async {
    final root = await _root();
    final captures = Directory('${root.path}/captures');
    await captures.create(recursive: true);
    final safeId = _safeId(captureId);
    return HcxCaptureFilesPaths(
      pcapngPath: '${captures.path}/$safeId.pcapng',
      hashPath: '${root.path}/$safeId.hc22000',
    );
  }

  @override
  Future<bool> exists(String path) => File(path).exists();

  @override
  Future<List<String>> readLines(String path) async {
    final file = File(path);
    if (!await file.exists()) return const [];
    return file.readAsLines();
  }

  @override
  Future<void> writeLines(String path, List<String> lines) async {
    await File(path)
        .writeAsString(lines.isEmpty ? '' : '${lines.join('\n')}\n');
  }

  @override
  Future<void> copyInto(String sourcePath, String destPath) async {
    final destination = File(destPath);
    await destination.parent.create(recursive: true);
    await File(sourcePath).openRead().pipe(destination.openWrite());
    final chmod = await Process.run('chmod', <String>['600', destPath]);
    if (chmod.exitCode != 0) {
      throw FileSystemException('chmod 600 failed', destPath);
    }
  }

  @override
  Future<void> deleteFile(String path) async {
    final file = File(path);
    if (await file.exists()) await file.delete();
  }

  Future<Directory> _root() async {
    final root = Directory(rootPath);
    await root.create(recursive: true);
    return root;
  }

  String _safeId(String value) =>
      value.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
}
