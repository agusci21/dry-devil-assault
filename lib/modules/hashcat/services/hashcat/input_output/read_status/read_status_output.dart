import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/hashcat/entities/hashcat_live_status.dart';

/// Resultado del poll de estado, con la temperatura del host si se pudo leer.
sealed class ReadHashcatStatusOutput {
  const ReadHashcatStatusOutput();
}

final class HashcatStatusSuccess extends ReadHashcatStatusOutput {
  const HashcatStatusSuccess({required this.status, this.temperatureC});

  final HashcatLiveStatus status;
  final double? temperatureC;
}

final class HashcatStatusFailed extends ReadHashcatStatusOutput {
  const HashcatStatusFailed(this.error);

  final AppError error;
}
