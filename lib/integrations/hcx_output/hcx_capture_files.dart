import 'dart:io';

import 'package:path_provider/path_provider.dart';

import 'package:dry_devil/integrations/hcx_output/i_hcx_capture_files.dart';

/// `IHcxCaptureFiles` backed by the application-support directory.
///
/// Widget/unit tests lack the path_provider plugin, so the integration falls
/// back to [Directory.systemTemp]; the injected resolver keeps tests isolated.
final class HcxCaptureFiles implements IHcxCaptureFiles {
  const HcxCaptureFiles({Future<Directory> Function()? directoryResolver})
    : _directoryResolver = directoryResolver;

  final Future<Directory> Function()? _directoryResolver;

  @override
  Future<HcxCaptureFilesPaths> prepare(String captureId) async {
    final root = await _root();
    // Raw dumps live in a persistent directory from the first packet, not in
    // a temp folder that can be cleaned by the OS after a crash or power cut.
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
    Directory base;
    try {
      base = await (_directoryResolver ?? getApplicationSupportDirectory)();
    } catch (_) {
      base = Directory.systemTemp;
    }
    final root = Directory('${base.path}/dry_devil/handshakes');
    await root.create(recursive: true);
    return root;
  }

  String _safeId(String value) =>
      value.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
}
