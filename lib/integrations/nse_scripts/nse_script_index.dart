import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dry_devil/integrations/nse_scripts/i_nse_script_index.dart';

/// Implementación de [INseScriptIndex] sobre el directorio de scripts de nmap.
///
/// Los archivos se leen de a uno y se descartan al terminar; sólo se conservan
/// las coincidencias por CVE (con un tope de entradas) para no consumir la
/// memoria de la Pi Zero 2 W. El directorio es inyectable para los tests.
final class NseScriptIndex implements INseScriptIndex {
  NseScriptIndex({
    this.scriptsDirectory = defaultScriptsDirectory,
    this.maxScripts = 2000,
    this.maxFileBytes = 512 * 1024,
    this.maxCacheEntries = 32,
  });

  /// Ruta estándar de los scripts NSE en Raspberry Pi OS / Debian.
  static const String defaultScriptsDirectory = '/usr/share/nmap/scripts';

  final String scriptsDirectory;

  /// Tope defensivo de archivos recorridos por búsqueda.
  final int maxScripts;

  /// Tope de bytes leídos por script (los NSE normales pesan mucho menos).
  final int maxFileBytes;

  /// Tope de CVEs cacheadas; se descarta la entrada más antigua.
  final int maxCacheEntries;

  static final RegExp _descriptionPattern = RegExp(
    r'description\s*=\s*\[\[(.*?)\]\]',
    caseSensitive: false,
    dotAll: true,
  );
  static final RegExp _whitespace = RegExp(r'\s+');

  final Map<String, List<NseScriptMatch>> _cache =
      <String, List<NseScriptMatch>>{};

  @override
  Future<List<NseScriptMatch>> searchCve(String cve) async {
    final normalized = cve.trim().toLowerCase();
    if (normalized.isEmpty) return const <NseScriptMatch>[];

    final cached = _cache[normalized];
    if (cached != null) return cached;

    final matches = await _search(normalized);
    _cache[normalized] = matches;
    if (_cache.length > maxCacheEntries) {
      _cache.remove(_cache.keys.first);
    }
    return matches;
  }

  Future<List<NseScriptMatch>> _search(String normalizedCve) async {
    final normalizedCveCompact = _compact(normalizedCve);
    if (normalizedCveCompact.isEmpty) return const <NseScriptMatch>[];
    final directory = Directory(scriptsDirectory);
    try {
      if (!await directory.exists()) return const <NseScriptMatch>[];
    } catch (_) {
      return const <NseScriptMatch>[];
    }

    final files = <File>[];
    try {
      await for (final entity in directory.list(followLinks: false)) {
        if (entity is! File) continue;
        if (!entity.path.toLowerCase().endsWith('.nse')) continue;
        files.add(entity);
        if (files.length >= maxScripts) break;
      }
    } catch (_) {
      return const <NseScriptMatch>[];
    }

    final matches = <NseScriptMatch>[];
    for (final file in files) {
      final scriptId = _scriptId(file.path);
      final nameMatches = _compact(scriptId).contains(normalizedCveCompact);
      final content = await _readCapped(file);
      final contentMatches =
          content != null && content.toLowerCase().contains(normalizedCve);
      if (!nameMatches && !contentMatches) continue;
      matches.add(
        NseScriptMatch(
          scriptId: scriptId,
          path: file.path,
          description: _description(content),
        ),
      );
    }

    matches.sort((a, b) => a.scriptId.compareTo(b.scriptId));
    return List<NseScriptMatch>.unmodifiable(matches);
  }

  /// Lee como máximo [maxFileBytes]; devuelve `null` si el archivo es enorme o
  /// no se puede leer.
  Future<String?> _readCapped(File file) async {
    final builder = BytesBuilder(copy: false);
    try {
      await for (final chunk in file.openRead()) {
        if (builder.length + chunk.length > maxFileBytes) return null;
        builder.add(chunk);
      }
    } catch (_) {
      return null;
    }
    return utf8.decode(builder.takeBytes(), allowMalformed: true);
  }

  String _scriptId(String path) {
    final name = path.split(Platform.pathSeparator).last;
    return name.toLowerCase().endsWith('.nse')
        ? name.substring(0, name.length - 4)
        : name;
  }

  /// Normaliza un texto quitando todo lo que no sea alfanumérico, para que
  /// `CVE-2017-5638`, `cve2017-5638` y `cve20175638` colisionen.
  String _compact(String text) =>
      text.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');

  String? _description(String? content) {
    if (content == null) return null;
    final match = _descriptionPattern.firstMatch(content);
    if (match == null) return null;
    for (final line in (match.group(1) ?? '').split('\n')) {
      final text = line.replaceAll(_whitespace, ' ').trim();
      if (text.isEmpty) continue;
      return text.length <= 160 ? text : '${text.substring(0, 157)}...';
    }
    return null;
  }
}
