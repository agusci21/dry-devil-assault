import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_session.dart';

sealed class ScanAccessPointsOutput {
  const ScanAccessPointsOutput();
}

final class ScanAccessPointsSuccess extends ScanAccessPointsOutput {
  const ScanAccessPointsSuccess(this.session);

  final HandshakeScanSession session;
}

final class ScanAccessPointsFailed extends ScanAccessPointsOutput {
  const ScanAccessPointsFailed(this.error);

  final AppError error;
}
