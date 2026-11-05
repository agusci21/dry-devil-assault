import 'dart:io';

import 'package:dry_devil/integrations/hotspot/i_hotspot_runtime_file.dart';

/// Signature used to restrict the runtime file permissions.
typedef ChmodFile = Future<int> Function(String path);

/// `dart:io` implementation of [IHotspotRuntimeFile].
///
/// The file is sourced by the POSIX script, so every value is single quoted and
/// embedded quotes are escaped. Permissions are tightened to `0600` right after
/// writing because the file contains the WPA passphrase.
final class HotspotRuntimeFile implements IHotspotRuntimeFile {
  HotspotRuntimeFile({this.path = defaultPath, ChmodFile? chmod})
    : _chmod = chmod ?? _defaultChmod;

  static const String defaultPath = '/etc/dry-devil/hotspot.env';

  final String path;
  final ChmodFile _chmod;

  @override
  Future<void> write(Map<String, String> values) async {
    final file = File(path);
    await file.parent.create(recursive: true);

    final contents = StringBuffer();
    for (final entry in values.entries) {
      contents.writeln('${entry.key}=${_quote(entry.value)}');
    }
    await file.writeAsString(contents.toString(), flush: true);

    final exitCode = await _chmod(path);
    if (exitCode != 0) {
      throw FileSystemException('chmod 0600 failed', path);
    }
  }

  static Future<int> _defaultChmod(String path) async {
    final result = await Process.run('chmod', <String>['600', path]);
    return result.exitCode;
  }

  static String _quote(String value) {
    return "'${value.replaceAll("'", "'\\''")}'";
  }
}
