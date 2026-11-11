// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/software/entities/audit_tool.dart';

/// Detecta e instala las herramientas descargables del Home.
abstract interface class IAuditToolInstaller {
  /// Devuelve el estado de todas las [AuditToolId].
  ///
  /// Una herramienta ausente es un estado normal: la implementación no debe
  /// fallar solo porque falte un ejecutable.
  Future<Result<List<AuditToolStatus>>> check();

  /// Instala las herramientas indicadas y devuelve el estado recalculado.
  Future<Result<List<AuditToolStatus>>> install(List<AuditToolId> tools);
}
