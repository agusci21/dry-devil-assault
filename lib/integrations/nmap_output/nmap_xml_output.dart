import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dry_devil/integrations/nmap_output/i_nmap_xml_output.dart';

/// Default [INmapXmlOutputFactory] backed by a private temporary directory.
///
/// The bound keeps a pathological `-p- --script vuln` report from exhausting
/// the 512 MB target: oversized reports are discarded and the console remains
/// available.
final class NmapXmlOutputFactory implements INmapXmlOutputFactory {
  const NmapXmlOutputFactory({this.maxBytes = 4 * 1024 * 1024});

  final int maxBytes;

  @override
  Future<INmapXmlOutput> create() async {
    final directory = await Directory.systemTemp.createTemp('dry_devil_nmap_');
    return _TempNmapXmlOutput(
      directory: directory,
      file: File('${directory.path}/report.xml'),
      maxBytes: maxBytes,
    );
  }
}

final class _TempNmapXmlOutput implements INmapXmlOutput {
  _TempNmapXmlOutput({
    required Directory directory,
    required File file,
    required int maxBytes,
  }) : _directory = directory,
       _file = file,
       _maxBytes = maxBytes;

  final Directory _directory;
  final File _file;
  final int _maxBytes;

  @override
  String get path => _file.path;

  @override
  Future<String?> readAndDelete() async {
    try {
      if (!await _file.exists()) return null;
      final builder = BytesBuilder(copy: false);
      await for (final chunk in _file.openRead()) {
        if (builder.length + chunk.length > _maxBytes) return null;
        builder.add(chunk);
      }
      return utf8.decode(builder.takeBytes(), allowMalformed: true);
    } on FileSystemException {
      return null;
    } finally {
      await _deleteDirectory();
    }
  }

  Future<void> _deleteDirectory() async {
    try {
      await _directory.delete(recursive: true);
    } on FileSystemException {
      // Best effort: the OS cleans the temporary directory on reboot.
    }
  }
}
