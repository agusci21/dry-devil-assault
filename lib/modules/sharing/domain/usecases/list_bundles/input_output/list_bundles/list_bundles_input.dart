import 'package:dry_devil/modules/sharing/entities/sharing_bundle.dart';

/// Entrada de `ListBundles`: filtro opcional por dirección.
final class ListBundlesInput {
  const ListBundlesInput({this.direction});

  final SharingBundleDirection? direction;
}
