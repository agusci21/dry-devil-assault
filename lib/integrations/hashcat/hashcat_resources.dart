import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'package:dry_devil/integrations/hashcat/hashcat_files.dart';
import 'package:dry_devil/integrations/hashcat/i_hashcat_files.dart';
import 'package:dry_devil/integrations/hashcat/i_hashcat_resources.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_wordlist.dart';

/// [IHashcatResources] respaldado por los assets del bundle y `dart:io`.
///
/// Las reglas se copian una sola vez a `<resources>/rules/`; el diccionario
/// incluido se copia a `<resources>/wordlists/`. Los diccionarios del sistema
/// se referencian por ruta y nunca se copian.
final class HashcatResources implements IHashcatResources {
  HashcatResources({
    AssetBundle? bundle,
    IHashcatFiles? files,
    List<String>? searchDirectories,
    int maxWordlistBytes = defaultMaxWordlistBytes,
  }) : _bundle = bundle ?? rootBundle,
       _files = files ?? HashcatFiles(),
       _searchDirectories = searchDirectories ?? defaultSearchDirectories,
       _maxWordlistBytes = maxWordlistBytes;

  /// Raíz de los assets de reglas declarada en `pubspec.yaml`.
  static const String assetRulesPrefix = 'assets/hashcat/rules';

  /// Raíz de los diccionarios empaquetados declarada en `pubspec.yaml`.
  static const String assetWordlistsPrefix = 'assets/hashcat/wordlists';

  /// Diccionario compacto que se copia junto a los recursos de hashcat.
  static const String bundledWordlistFileName =
      IHashcatResources.bundledWordlistFileName;

  /// Rutas del sistema que se escanean en la Raspberry Pi.
  static const List<String> defaultSearchDirectories = [
    '/usr/share/wordlists',
    '/usr/share/hashcat',
    '/opt/dry_devil/wordlists',
  ];

  /// Profundidad máxima de subdirectorios (la raíz es 0).
  static const int maxDepth = 2;

  /// Tope de seguridad para no listar diccionarios gigantes.
  static const int maxWordlists = 200;

  /// Tamaño máximo admitido por diccionario (2 GB).
  static const int defaultMaxWordlistBytes = 2 * 1024 * 1024 * 1024;

  final AssetBundle _bundle;
  final IHashcatFiles _files;
  final List<String> _searchDirectories;
  final int _maxWordlistBytes;

  @override
  Future<List<String>> syncRules(List<String> fileNames) async {
    if (fileNames.isEmpty) return const [];
    final resources = await _files.resourcesRoot();
    final rulesDirectory = Directory('${resources.path}/rules');
    await rulesDirectory.create(recursive: true);

    final paths = <String>[];
    for (final fileName in fileNames) {
      final targetPath = '${rulesDirectory.path}/${_safeFileName(fileName)}';
      final content = await _readAsset(fileName);
      final target = File(targetPath);
      final current = await target.exists()
          ? await target.readAsString()
          : null;
      if (current != content) {
        await _files.writeText(targetPath, content);
      }
      paths.add(targetPath);
    }
    return List<String>.unmodifiable(paths);
  }

  @override
  Future<List<HashcatWordlist>> listWordlists({String? customDirectory}) async {
    final customRoot = _normalizeCustomDirectory(customDirectory);
    final bundledRoot = await _syncBundledWordlist();
    final roots = <String>[
      for (final path in _searchDirectories) _normalizePath(path),
      bundledRoot,
      ?customRoot,
    ];

    final seen = <String>{};
    final found = <HashcatWordlist>[];
    for (final root in roots) {
      final directory = Directory(root);
      if (!await directory.exists()) continue;
      await _scan(directory, customRoot, bundledRoot, 0, seen, found);
    }

    found.sort(_compareWordlists);
    return List<HashcatWordlist>.unmodifiable(found.take(maxWordlists));
  }

  @override
  Future<String> writeSsidWordlist(
    String jobId,
    List<String> candidates,
  ) async {
    final paths = await _files.prepare(jobId);
    final lines = <String>[];
    final seen = <String>{};
    for (final candidate in candidates) {
      if (candidate.trim().isEmpty) continue;
      if (!seen.add(candidate)) continue;
      lines.add(candidate);
    }
    final content = lines.isEmpty ? '' : '${lines.join('\n')}\n';
    await _files.writeText(paths.ssidWordlistPath, content);
    return paths.ssidWordlistPath;
  }

  Future<void> _scan(
    Directory directory,
    String? customRoot,
    String? bundledRoot,
    int depth,
    Set<String> seen,
    List<HashcatWordlist> found,
  ) async {
    final entries = directory.list(followLinks: false);
    await for (final entity in entries) {
      final name = _baseName(entity.path);
      if (name.startsWith('.')) continue;

      if (entity is Directory) {
        if (depth < maxDepth) {
          await _scan(entity, customRoot, bundledRoot, depth + 1, seen, found);
        }
        continue;
      }
      if (entity is! File) continue;
      if (!name.toLowerCase().endsWith('.txt')) continue;

      final path = _normalizePath(entity.path);
      if (!seen.add(path)) continue;

      final size = await entity.length();
      if (size > _maxWordlistBytes) continue;

      found.add(
        HashcatWordlist(
          name: name,
          path: path,
          source: _sourceFor(name, path, customRoot, bundledRoot),
          sizeBytes: size,
        ),
      );
    }
  }

  /// Copia el diccionario incluido a `<resources>/wordlists/` si cambió.
  ///
  /// Devuelve la ruta del directorio aunque el asset no esté disponible (por
  /// ejemplo, en un build sin el asset); en ese caso no crea nada ni lanza.
  Future<String> _syncBundledWordlist() async {
    final resources = await _files.resourcesRoot();
    final directory = Directory('${resources.path}/wordlists');
    final content = await _readBundledWordlist();
    if (content != null) {
      await directory.create(recursive: true);
      final targetPath = '${directory.path}/$bundledWordlistFileName';
      final target = File(targetPath);
      if (!await target.exists() || !await _sameContent(target, content)) {
        await _files.writeText(targetPath, content);
      }
    }
    return directory.path;
  }

  Future<String?> _readBundledWordlist() async {
    try {
      return await _bundle.loadString(
        '$assetWordlistsPrefix/$bundledWordlistFileName',
      );
    } catch (_) {
      return null;
    }
  }

  Future<bool> _sameContent(File file, String content) async {
    try {
      return await file.readAsString() == content;
    } catch (_) {
      return false;
    }
  }

  HashcatWordlistSource _sourceFor(
    String name,
    String path,
    String? customRoot,
    String? bundledRoot,
  ) {
    if (bundledRoot != null &&
        name == bundledWordlistFileName &&
        _isUnder(path, bundledRoot)) {
      return HashcatWordlistSource.bundled;
    }
    if (customRoot != null && _isUnder(path, customRoot)) {
      return HashcatWordlistSource.custom;
    }
    return HashcatWordlistSource.system;
  }

  Future<String> _readAsset(String fileName) async {
    try {
      return await _bundle.loadString('$assetRulesPrefix/$fileName');
    } catch (error) {
      throw FlutterError('Hashcat rule asset missing: $fileName ($error)');
    }
  }

  String? _normalizeCustomDirectory(String? path) {
    final trimmed = path?.trim();
    if (trimmed == null || trimmed.isEmpty) return null;
    return _normalizePath(trimmed);
  }

  String _normalizePath(String path) => File(path).absolute.path;

  String _baseName(String path) => path.substring(path.lastIndexOf('/') + 1);

  bool _isUnder(String path, String root) {
    final prefix = root.endsWith('/') ? root : '$root/';
    return path == root || path.startsWith(prefix);
  }

  String _safeFileName(String fileName) {
    final base = fileName.split('/').last;
    return base.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
  }

  int _compareWordlists(HashcatWordlist a, HashcatWordlist b) {
    final byName = a.name.toLowerCase().compareTo(b.name.toLowerCase());
    if (byName != 0) return byName;
    return a.path.compareTo(b.path);
  }
}
