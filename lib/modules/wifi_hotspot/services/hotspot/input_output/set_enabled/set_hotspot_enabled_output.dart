import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/wifi_hotspot/entities/hotspot_status.dart';

/// Result of starting or stopping the hotspot.
sealed class SetHotspotEnabledOutput {
  const SetHotspotEnabledOutput();
}

final class SetHotspotEnabledSuccess extends SetHotspotEnabledOutput {
  const SetHotspotEnabledSuccess(this.status);

  final HotspotStatus status;
}

final class SetHotspotEnabledFailed extends SetHotspotEnabledOutput {
  const SetHotspotEnabledFailed(this.error);

  final AppError error;
}
