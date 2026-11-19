import 'package:dry_devil/core/errors/app_error.dart';

/// Resultado de `RemovePeer`.
sealed class RemovePeerOutput {
  const RemovePeerOutput();
}

final class RemovePeerSuccess extends RemovePeerOutput {
  const RemovePeerSuccess(this.peerId);

  final String peerId;
}

final class RemovePeerFailed extends RemovePeerOutput {
  const RemovePeerFailed(this.error);

  final AppError error;
}
