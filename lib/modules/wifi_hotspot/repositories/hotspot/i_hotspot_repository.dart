import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/wifi_hotspot/entities/hotspot_config.dart';
import 'package:dry_devil/modules/wifi_hotspot/entities/hotspot_status.dart';
import 'package:dry_devil/modules/wifi_hotspot/repositories/hotspot/query/read_hotspot_config_query.dart';
import 'package:dry_devil/modules/wifi_hotspot/repositories/hotspot/query/read_hotspot_status_query.dart';
import 'package:dry_devil/modules/wifi_hotspot/repositories/hotspot/query/save_hotspot_config_command.dart';
import 'package:dry_devil/modules/wifi_hotspot/repositories/hotspot/query/set_hotspot_enabled_query.dart';

/// Domain contract to persist and control the own WiFi hotspot.
abstract interface class IHotspotRepository {
  /// Reads the persisted configuration (defaults when nothing is stored).
  Future<Result<HotspotConfig>> readConfig(ReadHotspotConfigQuery query);

  /// Persists the configuration.
  Future<Result<HotspotConfig>> saveConfig(SaveHotspotConfigCommand command);

  /// Reads the configuration plus the runtime unit and SSH state.
  Future<Result<HotspotStatus>> readStatus(ReadHotspotStatusQuery query);

  /// Starts or stops the unit on demand and returns the resulting status.
  Future<Result<HotspotStatus>> setEnabled(SetHotspotEnabledQuery query);
}
