import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/sharing/services/artifacts/input_output/artifact_models.dart';

/// Resultado de `SendBundle`.
sealed class SendBundleOutput {
  const SendBundleOutput();
}

final class SendBundleSuccess extends SendBundleOutput {
  const SendBundleSuccess(this.artifact);

  /// Descriptor que registró el peer al aceptar la subida.
  final ArtifactDescriptor artifact;
}

final class SendBundleFailed extends SendBundleOutput {
  const SendBundleFailed(this.error);

  final AppError error;
}
