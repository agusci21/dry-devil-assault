import 'package:dry_devil/modules/wifi_hotspot/entities/hotspot_config.dart';

/// Command to persist a hotspot configuration.
final class SaveHotspotConfigCommand {
  const SaveHotspotConfigCommand(this.config);

  final HotspotConfig config;
}
