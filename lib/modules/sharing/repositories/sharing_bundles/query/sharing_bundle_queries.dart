import 'package:dry_devil/modules/sharing/entities/sharing_bundle.dart';

/// Inserta o reemplaza un paquete por su [SharingBundle.id] local.
final class SaveBundleCommand {
  const SaveBundleCommand({required this.bundle});

  final SharingBundle bundle;
}

/// Lee el historial de paquetes, opcionalmente filtrado por dirección.
final class FindAllBundlesQuery {
  const FindAllBundlesQuery({this.direction});

  final SharingBundleDirection? direction;
}

/// Busca el paquete con el `bundleId` global indicado.
///
/// La ausencia no es un error de infraestructura: el repositorio devuelve
/// `Success(null)` para que el caso de uso decida entre crear, reutilizar o
/// reportar el conflicto de idempotencia.
final class FindBundleQuery {
  const FindBundleQuery({required this.bundleId});

  final String bundleId;
}
