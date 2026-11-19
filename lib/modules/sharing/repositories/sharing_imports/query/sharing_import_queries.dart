import 'package:dry_devil/modules/sharing/entities/imported_ref.dart';

/// Registra el mapa id-origen → id-local de una captura importada.
final class RegisterImportCommand {
  const RegisterImportCommand({required this.ref});

  final ImportedRef ref;
}

/// Consulta si una clave de importación ya existe.
final class HasImportQuery {
  const HasImportQuery({required this.key});

  /// Clave de la caja: `<bundleId>:<kind>:<sourceRecordId>`.
  final String key;
}

/// Lee el `ImportedRef` registrado para una clave, si existe.
final class FindImportQuery {
  const FindImportQuery({required this.key});

  /// Clave de la caja: `<bundleId>:<kind>:<sourceRecordId>`.
  final String key;
}
