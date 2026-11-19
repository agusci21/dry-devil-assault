import 'dart:io';

import 'package:equatable/equatable.dart';

/// Directorios de trabajo del intercambio entre dispositivos.
///
/// Todo vive bajo `<appSupport>/dry_devil/sharing/`; el llamador decide cuándo
/// y qué copiar, y aplica el límite de tamaño de cada paquete.
final class SharingPaths extends Equatable {
  const SharingPaths({
    required this.rootPath,
    required this.bundlesPath,
    required this.incomingPath,
    required this.workPath,
  });

  final String rootPath;

  /// Paquetes `.ddshare` preparados para enviar.
  final String bundlesPath;

  /// Paquetes recibidos o en curso de recepción.
  final String incomingPath;

  /// Directorio temporal de extracción/validación.
  final String workPath;

  @override
  List<Object?> get props => [rootPath, bundlesPath, incomingPath, workPath];
}

/// Metadatos de un `.ddshare` ya presente en el directorio de entrada.
///
/// Es solo información de filesystem: no abre ni valida el paquete. El caso de
/// uso decide si está registrado y cómo mostrarlo.
final class SharingFileInfo extends Equatable {
  const SharingFileInfo({
    required this.name,
    required this.path,
    required this.size,
    required this.modifiedAt,
  });

  final String name;
  final String path;
  final int size;
  final DateTime modifiedAt;

  @override
  List<Object?> get props => [name, path, size, modifiedAt];
}

/// Límite de filesystem del intercambio entre dispositivos.
///
/// No decide tamaños ni valida contenido: solo prepara directorios, resuelve
/// rutas y copia archivos. El límite de tamaño pertenece al caso de uso.
abstract interface class ISharingFiles {
  /// Crea (idempotente) los directorios `bundles`, `incoming` y `work`.
  Future<SharingPaths> prepare();

  /// Ruta dentro de `bundles` con el nombre saneado (sin `..` ni separadores).
  ///
  /// [prepare] debe haberse esperado antes de resolver la raíz definitiva. Sin
  /// preparación previa, `DirectorySharingFiles` usa su `rootPath` conocido y
  /// `SharingFiles` cae en [Directory.systemTemp].
  String bundlePath(String fileName);

  /// Ruta dentro de `incoming` con el nombre saneado.
  String incomingPath(String fileName);

  /// Copia [source] en [destPath] por stream, creando el directorio padre y
  /// dejando el destino con permisos `0600`.
  Future<void> copyInto(File source, String destPath);

  /// Aplica permisos `0600` a [path].
  Future<void> chmod0600(String path);

  /// Lista los `.ddshare` del directorio `incoming`, sin abrirlos.
  ///
  /// Devuelve los metadatos de filesystem; un archivo ilegible se omite.
  Future<List<SharingFileInfo>> listIncoming();

  /// `true` si [path] existe como archivo o directorio.
  Future<bool> exists(String path);

  /// Tamaño real de [path] en bytes; `0` si no existe o no es un archivo.
  Future<int> fileSize(String path);

  /// Borra [path]; si es un directorio, lo hace recursivamente.
  ///
  /// Es idempotente: un path inexistente no es un error.
  Future<void> deleteRecursive(String path);
}
