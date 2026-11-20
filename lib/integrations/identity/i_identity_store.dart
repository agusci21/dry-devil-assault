// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/trusted_devices/entities/local_identity.dart';

/// Almacén de la identidad Ed25519 local (archivo `0600`).
///
/// Es el límite de I/O del archivo de identidad y usa [Result] para distinguir
/// "no existe" (`Success(null)`) de "existe pero es inválido" ([Failure]). Un
/// archivo corrupto **nunca** se regenera en silencio: [createIfAbsent] falla
/// cerrado con el mismo [AppError] de [read].
abstract interface class IIdentityStore {
  /// Identidad existente, `null` si el archivo no existe.
  Future<Result<LocalIdentity?>> read();

  /// Devuelve la identidad existente o la crea una sola vez.
  ///
  /// Es idempotente y segura ante dos procesos que compiten: uno publica y el
  /// otro lee el archivo ganador. Si el archivo existe pero no valida, no se
  /// regenera.
  Future<Result<LocalIdentity>> createIfAbsent({required String name});

  /// Contenido del archivo para diagnóstico, con la clave privada redactada.
  Future<Result<String?>> readRaw();
}
