import 'package:dry_devil/modules/sharing/entities/cracked_network.dart';

/// Resultado de comparar un resultado local con uno entrante.
enum SharingConflictDecision { keep, replace, conflict }

/// Política de conflicto para fusionar contraseñas recuperadas por `hashKey`.
///
/// Es lógica de dominio pura: no conoce Hive, la UI ni el transporte. El
/// repositorio la aplica al persistir y los casos de uso pueden reutilizarla
/// para una vista previa sin escribir.
final class SharingConflictPolicy {
  const SharingConflictPolicy();

  /// Decide si el resultado entrante reemplaza, se descarta o choca con el
  /// existente.
  ///
  /// Reglas, en orden:
  /// 1. Sin existente, el entrante se inserta ([SharingConflictDecision.replace]).
  /// 2. Un password vacío o solo espacios nunca reemplaza uno existente con
  ///    password: se conserva el existente ([SharingConflictDecision.keep]).
  /// 3. Gana el `crackedAt` más reciente comparado en UTC.
  /// 4. Empate exacto de `crackedAt`: [SharingConflictDecision.conflict] y se
  ///    conserva el existente.
  SharingConflictDecision decide({
    CrackedNetwork? existing,
    required CrackedNetwork incoming,
  }) {
    if (existing == null) return SharingConflictDecision.replace;

    final existingHasPassword = existing.password.trim().isNotEmpty;
    final incomingHasPassword = incoming.password.trim().isNotEmpty;
    if (!incomingHasPassword && existingHasPassword) {
      return SharingConflictDecision.keep;
    }

    final incomingAt = incoming.crackedAt.toUtc();
    final existingAt = existing.crackedAt.toUtc();
    if (incomingAt.isAfter(existingAt)) return SharingConflictDecision.replace;
    if (incomingAt.isBefore(existingAt)) return SharingConflictDecision.keep;
    return SharingConflictDecision.conflict;
  }
}
