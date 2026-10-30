import 'dart:io';

import 'package:equatable/equatable.dart';

/// Rutas de los artefactos de un trabajo de hashcat.
///
/// Todo vive bajo `<appSupport>/dry_devil/hashcat/jobs/<jobId>/`; las reglas
/// sincronizadas viven aparte en `<appSupport>/dry_devil/hashcat/resources/`.
final class HashcatJobPaths extends Equatable {
  const HashcatJobPaths({
    required this.jobId,
    required this.directoryPath,
    required this.restoreFilePath,
    required this.potfilePath,
    required this.outfilePath,
    required this.ssidWordlistPath,
    required this.logPath,
  });

  /// Identificador saneado del trabajo (solo `[a-zA-Z0-9_-]`).
  final String jobId;

  final String directoryPath;
  final String restoreFilePath;
  final String potfilePath;
  final String outfilePath;
  final String ssidWordlistPath;
  final String logPath;

  @override
  List<Object?> get props => [
    jobId,
    directoryPath,
    restoreFilePath,
    potfilePath,
    outfilePath,
    ssidWordlistPath,
    logPath,
  ];
}

/// Límite de filesystem para los archivos de hashcat.
abstract interface class IHashcatFiles {
  /// Crea `<root>/jobs/<safeId>/` y devuelve las rutas del trabajo.
  Future<HashcatJobPaths> prepare(String jobId);

  /// `<root>/resources`, creado de forma recursiva.
  Future<Directory> resourcesRoot();

  Future<bool> exists(String path);

  /// Contenido del archivo, o `''` cuando no existe.
  Future<String> readText(String path);

  /// Escribe [content] creando el directorio padre si hace falta.
  Future<void> writeText(String path, String content);

  /// Borra `<root>/jobs/<safeId>/` de forma recursiva si existe.
  Future<void> deleteJob(String jobId);
}
