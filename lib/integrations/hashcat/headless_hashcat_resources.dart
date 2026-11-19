// SPDX-License-Identifier: AGPL-3.0-or-later
//
// `IHashcatResources` sin Flutter.
//
// Lo usa el daemon headless (`dart compile exe`): las reglas y el diccionario
// empaquetado viven en los assets del bundle de Flutter, que aquí no existen.
// `syncRules` devuelve una lista vacía y `listWordlists` no inventa rutas; el
// daemon conserva el diccionario de SSID del propio trabajo.
//
// El kiosco sigue usando `HashcatResources`.
import 'package:dry_devil/integrations/hashcat/i_hashcat_files.dart';
import 'package:dry_devil/integrations/hashcat/i_hashcat_resources.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_wordlist.dart';

/// [IHashcatResources] sin `package:flutter` ni assets empaquetados.
final class HeadlessHashcatResources implements IHashcatResources {
  const HeadlessHashcatResources({required IHashcatFiles files})
    : _files = files;

  final IHashcatFiles _files;

  /// Sin assets de reglas en el daemon: no hay nada que sincronizar.
  ///
  /// No lanza excepción porque el repositorio trata la lista vacía como "sin
  /// reglas personalizadas" y el job sigue siendo válido.
  @override
  Future<List<String>> syncRules(List<String> fileNames) async => const [];

  /// Sin assets ni directorios configurados en el daemon: lista vacía.
  ///
  /// [customDirectory] se ignora a propósito: el daemon no escanea el sistema
  /// de archivos por diccionarios; eso queda en la UI, que sí tiene assets.
  @override
  Future<List<HashcatWordlist>> listWordlists({
    String? customDirectory,
  }) async => const [];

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
}
