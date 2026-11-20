// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';
import 'dart:io';

import 'package:dry_devil/core/constants/app_constants.dart';
import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/integrations/crypto/i_crypto_engine.dart';
import 'package:dry_devil/integrations/identity/i_identity_store.dart';
import 'package:dry_devil/modules/trusted_devices/entities/local_identity.dart';

/// [IIdentityStore] en un archivo JSON `0600` bajo un `rootPath` inyectado.
///
/// La escritura no sobrescribe nunca: el archivo se crea con exclusividad real
/// (`File.create(exclusive: true)`, que falla con `EEXIST`), se le aplica
/// `chmod 0600` antes de escribir y recién entonces se vuelca el JSON completo
/// con `flush`. Así dos procesos que arrancan a la vez no se pisan: uno crea y
/// el otro lee la identidad ganadora, tolerando que todavía esté escribiendo.
final class IdentityFileStore implements IIdentityStore {
  IdentityFileStore({
    required String rootPath,
    required ICryptoEngine crypto,
    this.fileName = defaultFileName,
  }) : _rootPathResolver = _fixedRoot(rootPath),
       _crypto = crypto;

  /// Variante para composition roots que resuelven la raíz de forma asíncrona
  /// (por ejemplo `path_provider` en la app Flutter).
  IdentityFileStore.resolved({
    required Future<String> Function() rootPathResolver,
    required ICryptoEngine crypto,
    this.fileName = defaultFileName,
  }) : _rootPathResolver = rootPathResolver,
       _crypto = crypto;

  static const String defaultFileName = 'identity_ed25519.json';

  static final List<int> _probe = utf8.encode('dry-devil/identity-probe/v1');
  static final RegExp _keyIdPattern = RegExp(r'^[0-9a-f]{64}$');

  /// Reintentos para leer al ganador mientras termina de escribir el JSON.
  static const int _readWinnerAttempts = 20;
  static const Duration _readWinnerDelay = Duration(milliseconds: 25);

  final Future<String> Function() _rootPathResolver;
  final ICryptoEngine _crypto;
  final String fileName;

  @override
  Future<Result<LocalIdentity?>> read() async {
    try {
      final file = await _file();
      if (!await file.exists()) return const Success<LocalIdentity?>(null);
      return await _decode(await file.readAsString());
    } on Object catch (error) {
      return Failure(
        CouldNotExecute('identity_read_failed', details: '$error'),
      );
    }
  }

  @override
  Future<Result<LocalIdentity>> createIfAbsent({required String name}) async {
    final existing = await read();
    switch (existing) {
      case Failure<LocalIdentity?>(:final error):
        // Falla cerrado: un archivo corrupto o ilegible no se regenera.
        return Failure(error);
      case Success<LocalIdentity?>(:final value):
        if (value != null) return Success(value);
    }

    File? file;
    var published = false;
    try {
      file = await _file();
      await file.parent.create(recursive: true);

      final identity = await _generate(name);

      // Creación exclusiva: `EEXIST` significa que otro proceso ganó la carrera.
      try {
        await file.create(exclusive: true);
      } on FileSystemException {
        if (await file.exists()) return await _readWinner();
        rethrow;
      }
      published = true;

      // Los permisos se aplican antes de escribir el contenido.
      await _chmod0600(file.path);
      await file.writeAsString(jsonEncode(_toJson(identity)), flush: true);
      return Success(identity);
    } on Object catch (error) {
      // Nunca se deja un archivo parcial propio: el fallo es cerrado.
      if (published && file != null) await _deleteQuietly(file);
      return Failure(
        CouldNotExecute('identity_write_failed', details: '$error'),
      );
    }
  }

  /// Lee al ganador de la carrera tolerando que aún esté escribiendo el JSON.
  ///
  /// Si tras los reintentos el archivo sigue corrupto o ilegible, se devuelve
  /// ese `AppError` sin regenerar la identidad.
  Future<Result<LocalIdentity>> _readWinner() async {
    Result<LocalIdentity?> winner = const Success<LocalIdentity?>(null);
    for (var attempt = 0; attempt < _readWinnerAttempts; attempt++) {
      winner = await read();
      if (winner case Success<LocalIdentity?>(value: final value?)) {
        return Success(value);
      }
      if (attempt < _readWinnerAttempts - 1) {
        await Future<void>.delayed(_readWinnerDelay);
      }
    }
    return switch (winner) {
      Failure<LocalIdentity?>(:final error) => Failure<LocalIdentity>(error),
      Success<LocalIdentity?>() => const Failure<LocalIdentity>(
        InvalidOperation('identity_publish_lost'),
      ),
    };
  }

  @override
  Future<Result<String?>> readRaw() async {
    try {
      final file = await _file();
      if (!await file.exists()) return const Success<String?>(null);
      return Success<String?>(_redact(await file.readAsString()));
    } on Object catch (error) {
      return Failure(
        CouldNotExecute('identity_read_failed', details: '$error'),
      );
    }
  }

  Future<File> _file() async {
    final root = (await _rootPathResolver()).trim();
    if (root.isEmpty) {
      throw FileSystemException('identity root path is empty');
    }
    return File('$root/$fileName');
  }

  Future<LocalIdentity> _generate(String name) async {
    final keys = await _crypto.generateKeyPair();
    final trimmed = name.trim();
    return LocalIdentity(
      deviceId: _crypto.guidV4(),
      publicKey: keys.publicKey,
      privateKey: keys.privateKey,
      keyId: _crypto.sha256Hex(keys.publicKey),
      createdAt: DateTime.now().toUtc(),
      name: trimmed.isEmpty ? AppConstants.appName : trimmed,
    );
  }

  Future<void> _deleteQuietly(File file) async {
    try {
      if (await file.exists()) await file.delete();
    } on Object {
      // El borrado se ignora: nunca debe ocultar el error original.
    }
  }

  Future<Result<LocalIdentity?>> _decode(String raw) async {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return _corrupt();

      final schemaVersion = decoded['schemaVersion'];
      if (schemaVersion is! int) return _corrupt();
      if (schemaVersion != LocalIdentity.currentSchemaVersion) {
        return const Failure<LocalIdentity?>(
          InvalidOperation('identity_unsupported_schema'),
        );
      }

      final algorithm = decoded['algorithm'];
      if (algorithm != LocalIdentity.ed25519Algorithm) {
        return const Failure<LocalIdentity?>(
          InvalidOperation('identity_unsupported_algorithm'),
        );
      }

      final deviceId = decoded['deviceId'];
      final name = decoded['name'];
      final keyId = decoded['keyId'];
      final createdAtRaw = decoded['createdAt'];
      final publicRaw = decoded['publicKey'];
      final privateRaw = decoded['privateKey'];
      if (deviceId is! String ||
          deviceId.trim().isEmpty ||
          name is! String ||
          keyId is! String ||
          !_keyIdPattern.hasMatch(keyId) ||
          createdAtRaw is! String ||
          publicRaw is! String ||
          privateRaw is! String) {
        return _corrupt();
      }

      final publicKey = base64Decode(publicRaw);
      final privateKey = base64Decode(privateRaw);
      if (keyId != _crypto.sha256Hex(publicKey)) {
        return const Failure<LocalIdentity?>(
          InvalidOperation('identity_key_id_mismatch'),
        );
      }

      // Verifica que la semilla privada corresponda a la clave pública. Si no,
      // se falla cerrado en vez de aceptar un par inconsistente.
      final signature = await _crypto.sign(_probe, privateKey);
      if (!await _crypto.verify(publicKey, _probe, signature)) {
        return const Failure<LocalIdentity?>(
          InvalidOperation('identity_key_pair_mismatch'),
        );
      }

      return Success<LocalIdentity?>(
        LocalIdentity(
          deviceId: deviceId,
          publicKey: publicKey,
          privateKey: privateKey,
          keyId: keyId,
          createdAt: DateTime.parse(createdAtRaw).toUtc(),
          name: name,
          schemaVersion: schemaVersion,
          algorithm: algorithm,
        ),
      );
    } on FormatException {
      return _corrupt();
    } on Object {
      return _corrupt();
    }
  }

  static Failure<LocalIdentity?> _corrupt() =>
      const Failure(InvalidOperation('identity_corrupt'));

  static Map<String, Object?> _toJson(LocalIdentity identity) => {
    'schemaVersion': identity.schemaVersion,
    'deviceId': identity.deviceId,
    'algorithm': identity.algorithm,
    'publicKey': base64Encode(identity.publicKey),
    'privateKey': base64Encode(identity.privateKey),
    'keyId': identity.keyId,
    'createdAt': identity.createdAt.toUtc().toIso8601String(),
    'name': identity.name,
  };

  /// Nunca devuelve la clave privada, ni siquiera si el JSON está corrupto.
  static String _redact(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        decoded['privateKey'] = '<redacted>';
        return const JsonEncoder.withIndent('  ').convert(decoded);
      }
    } on Object {
      // JSON corrupto: no se replica el contenido crudo.
    }
    return '<unparseable identity file>';
  }

  static Future<String> Function() _fixedRoot(String rootPath) =>
      () async => rootPath;

  static Future<void> _chmod0600(String path) async {
    final result = await Process.run('chmod', <String>['600', path]);
    if (result.exitCode != 0) {
      throw FileSystemException('chmod 0600 failed', path);
    }
  }
}
