import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dry_devil/integrations/msf_output/i_msf_rc_output.dart';

/// Implementación de [IMsfRcOutput] sobre un directorio temporal privado.
///
/// El límite de [maxBytes] evita que un `.rc` inesperadamente grande consuma la
/// memoria de la Pi; el contenido normal son unas pocas líneas.
final class MsfRcOutput implements IMsfRcOutput {
  const MsfRcOutput({this.maxBytes = 1024 * 1024});

  /// Prefijo del directorio temporal; se usa para no borrar rutas ajenas.
  static const String directoryPrefix = 'dry_devil_msf_';

  final int maxBytes;

  @override
  Future<String> write(String content) async {
    final directory = await Directory.systemTemp.createTemp(directoryPrefix);
    try {
      final file = File('${directory.path}/session.rc');
      await file.writeAsString(content, flush: true);
      final chmod = await Process.run('chmod', <String>['600', file.path]);
      if (chmod.exitCode != 0) {
        throw FileSystemException(
          'No se pudieron aplicar permisos 0600 al archivo .rc.',
          file.path,
        );
      }
      return file.path;
    } catch (_) {
      await _deleteDirectory(directory);
      rethrow;
    }
  }

  @override
  Future<String?> readAndDelete(String path) async {
    final file = File(path);
    try {
      if (!await file.exists()) return null;
      final builder = BytesBuilder(copy: false);
      await for (final chunk in file.openRead()) {
        if (builder.length + chunk.length > maxBytes) return null;
        builder.add(chunk);
      }
      return utf8.decode(builder.takeBytes(), allowMalformed: true);
    } on FileSystemException {
      return null;
    } finally {
      await _deleteFile(file);
      final directory = file.parent;
      if (_isOwnDirectory(directory.path)) {
        await _deleteDirectory(directory);
      }
    }
  }

  bool _isOwnDirectory(String path) {
    final name = path.split(Platform.pathSeparator).last;
    return name.startsWith(directoryPrefix);
  }

  Future<void> _deleteFile(File file) async {
    try {
      if (await file.exists()) await file.delete();
    } on FileSystemException {
      // Best effort: el SO limpia el directorio temporal al reiniciar.
    }
  }

  Future<void> _deleteDirectory(Directory directory) async {
    try {
      if (await directory.exists()) await directory.delete(recursive: true);
    } on FileSystemException {
      // Best effort: el SO limpia el directorio temporal al reiniciar.
    }
  }
}
