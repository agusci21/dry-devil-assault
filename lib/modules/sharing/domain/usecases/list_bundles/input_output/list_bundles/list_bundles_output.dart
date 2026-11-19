import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/sharing/entities/sharing_bundle.dart';

/// Resultado de `ListBundles`.
sealed class ListBundlesOutput {
  const ListBundlesOutput();
}

final class ListBundlesSuccess extends ListBundlesOutput {
  const ListBundlesSuccess(this.bundles);

  final List<SharingBundle> bundles;
}

final class ListBundlesFailed extends ListBundlesOutput {
  const ListBundlesFailed(this.error);

  final AppError error;
}
