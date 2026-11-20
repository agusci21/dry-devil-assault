// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';
import 'dart:io';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/logging/i_app_logger.dart';
import 'package:dry_devil/core/logging/noop_app_logger.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/integrations/crypto/i_crypto_engine.dart';

/// Token de administración local del servidor de confianza HTTP.
///
/// Vive en `<rootPath>/trust_admin_token` con permisos `0600`. La creación es
/// exclusiva (`EEXIST` = otro proceso ganó la carrera) y los permisos se
/// aplican antes de escribir el contenido. Un archivo existente pero inválido
/// nunca se regenera: falla cerrado para no invalidar en silencio a los pares
/// que ya lo conocen.
final class TrustAdminTokenStore {
  TrustAdminTokenStore({
    required String rootPath,
    required ICryptoEngine crypto,
    IAppLogger logger = const NoopAppLogger(),
  }) : _rootPath = rootPath,
       _crypto = crypto,
       _logger = logger;

  /// Nombre de archivo estable dentro de [rootPath].
  static const String fileName = 'trust_admin_token';

  /// 32 bytes en base64Url sin padding.
  static const int tokenLength = 43;

  static const String _missing = 'trust_admin_token_missing';
  static const String _invalid = 'trust_admin_token_invalid';
  static const String _readFailed = 'trust_admin_token_read_failed';
  static const String _writeFailed = 'trust_admin_token_write_failed';
  static const String _rootInvalid = 'trust_admin_token_root_invalid';

  static const int _generatedBytes = 32;
  static const int _minimumLength = 32;

  /// Reintentos para leer al ganador mientras termina de escribir el token.
  static const int _readWinnerAttempts = 20;
  static const Duration _readWinnerDelay = Duration(milliseconds: 25);

  static final RegExp _tokenPattern = RegExp(r'^[A-Za-z0-9_-]+$');

  final String _rootPath;
  final ICryptoEngine _crypto;
  final IAppLogger _logger;

  /// Ruta absoluta del archivo del token.
  String get path {
    final root = _rootPath.trim();
    if (root.isEmpty) return fileName;
    final separator = Platform.pathSeparator;
    return root.endsWith(separator)
        ? '$root$fileName'
        : '$root$separator$fileName';
  }

  /// Devuelve el token existente o lo crea si todavía no existe.
  ///
  /// - Token válido ⇒ se devuelve tal cual (idempotente).
  /// - Archivo ausente ⇒ se crea con 32 bytes CSPRNG en base64Url (43 chars).
  /// - Archivo presente pero inválido ⇒ `trust_admin_token_invalid`, sin
  ///   regenerar.
  Future<Result<String>> ensure() async {
    final existing = await read();
    switch (existing) {
      case Success<String>(:final value):
        return Success(value);
      case Failure<String>(:final error):
        if (error is! NotFound) return Failure<String>(error);
    }

    final root = _rootPath.trim();
    if (root.isEmpty) {
      _logger.error(_rootInvalid, 'trust admin token root path is empty');
      return const Failure(CouldNotExecute(_rootInvalid));
    }

    File? file;
    var published = false;
    try {
      file = File(path);
      await file.parent.create(recursive: true);

      final token = _generate();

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
      await file.writeAsString(token, flush: true);
      return Success(token);
    } on Object catch (error) {
      // Nunca se deja un archivo parcial propio: el fallo es cerrado.
      if (published && file != null) await _deleteQuietly(file);
      _logger.error(_writeFailed, 'trust admin token write failed');
      return Failure(CouldNotExecute(_writeFailed, details: '$error'));
    }
  }

  /// Lee el token existente. Ausente ⇒ `trust_admin_token_missing`;
  /// contenido inválido ⇒ `trust_admin_token_invalid`.
  Future<Result<String>> read() async {
    try {
      final file = File(path);
      if (!await file.exists()) {
        return const Failure<String>(NotFound(_missing));
      }
      final token = (await file.readAsString()).trim();
      if (!_isValid(token)) {
        return const Failure<String>(InvalidOperation(_invalid));
      }
      return Success(token);
    } on Object catch (error) {
      _logger.error(_readFailed, 'trust admin token read failed');
      return Failure(CouldNotExecute(_readFailed, details: '$error'));
    }
  }

  /// Lee al ganador de la carrera tolerando que aún esté escribiendo el token.
  Future<Result<String>> _readWinner() async {
    Result<String> winner = const Failure<String>(InvalidOperation(_invalid));
    for (var attempt = 0; attempt < _readWinnerAttempts; attempt++) {
      winner = await read();
      if (winner case Success<String>(:final value)) return Success(value);
      if (attempt < _readWinnerAttempts - 1) {
        await Future<void>.delayed(_readWinnerDelay);
      }
    }
    return switch (winner) {
      Failure<String>(:final error) => Failure<String>(error),
      Success<String>() => const Failure<String>(
        InvalidOperation('trust_admin_token_publish_lost'),
      ),
    };
  }

  String _generate() {
    final bytes = _crypto.randomBytes(_generatedBytes);
    return base64UrlEncode(bytes).replaceAll('=', '');
  }

  static bool _isValid(String token) =>
      token.length >= _minimumLength && _tokenPattern.hasMatch(token);

  static Future<void> _chmod0600(String path) async {
    final result = await Process.run('chmod', <String>['600', path]);
    if (result.exitCode != 0) {
      throw FileSystemException('chmod 0600 failed', path);
    }
  }

  static Future<void> _deleteQuietly(File file) async {
    try {
      if (await file.exists()) await file.delete();
    } on Object {
      // El borrado se ignora: nunca debe ocultar el error original.
    }
  }
}
