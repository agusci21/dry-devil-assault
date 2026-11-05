import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/modules/wifi_hotspot/entities/hotspot_config.dart';

/// Result of changing the hidden-SSID flag.
sealed class SetHotspotHiddenOutput {
  const SetHotspotHiddenOutput();
}

final class SetHotspotHiddenSuccess extends SetHotspotHiddenOutput {
  const SetHotspotHiddenSuccess(this.config);

  final HotspotConfig config;
}

final class SetHotspotHiddenFailed extends SetHotspotHiddenOutput {
  const SetHotspotHiddenFailed(this.error);

  final AppError error;
}
