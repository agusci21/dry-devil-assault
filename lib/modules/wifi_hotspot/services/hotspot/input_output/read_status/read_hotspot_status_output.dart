import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/wifi_hotspot/entities/hotspot_status.dart';

/// Result of reading the hotspot runtime status.
sealed class ReadHotspotStatusOutput {
  const ReadHotspotStatusOutput();
}

final class ReadHotspotStatusSuccess extends ReadHotspotStatusOutput {
  const ReadHotspotStatusSuccess(this.status);

  final HotspotStatus status;
}

final class ReadHotspotStatusFailed extends ReadHotspotStatusOutput {
  const ReadHotspotStatusFailed(this.error);

  final AppError error;
}
