import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/sharing/services/peer/input_output/peer_models.dart';

/// Resultado de `ListRemoteBundles`.
sealed class ListRemoteBundlesOutput {
  const ListRemoteBundlesOutput();
}

final class ListRemoteBundlesSuccess extends ListRemoteBundlesOutput {
  const ListRemoteBundlesSuccess(this.artifacts);

  /// Paquetes que anuncia el peer en `GET /v1/artifacts`.
  final List<RemoteArtifact> artifacts;
}

final class ListRemoteBundlesFailed extends ListRemoteBundlesOutput {
  const ListRemoteBundlesFailed(this.error);

  final AppError error;
}
