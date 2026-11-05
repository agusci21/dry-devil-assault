import 'package:dry_devil/modules/wifi_hotspot/services/hotspot/input_output/read_status/read_hotspot_status_input.dart';
import 'package:dry_devil/modules/wifi_hotspot/services/hotspot/input_output/read_status/read_hotspot_status_output.dart';
import 'package:dry_devil/modules/wifi_hotspot/services/hotspot/input_output/regenerate_credentials/regenerate_credentials_input.dart';
import 'package:dry_devil/modules/wifi_hotspot/services/hotspot/input_output/regenerate_credentials/regenerate_credentials_output.dart';
import 'package:dry_devil/modules/wifi_hotspot/services/hotspot/input_output/set_enabled/set_hotspot_enabled_input.dart';
import 'package:dry_devil/modules/wifi_hotspot/services/hotspot/input_output/set_enabled/set_hotspot_enabled_output.dart';
import 'package:dry_devil/modules/wifi_hotspot/services/hotspot/input_output/set_hidden/set_hotspot_hidden_input.dart';
import 'package:dry_devil/modules/wifi_hotspot/services/hotspot/input_output/set_hidden/set_hotspot_hidden_output.dart';

/// Use cases of the own WiFi hotspot consumed by the cubit.
abstract interface class IHotspotService {
  Future<ReadHotspotStatusOutput> readStatus(ReadHotspotStatusInput input);

  Future<SetHotspotEnabledOutput> setEnabled(SetHotspotEnabledInput input);

  Future<RegenerateCredentialsOutput> regenerateCredentials(
    RegenerateCredentialsInput input,
  );

  Future<SetHotspotHiddenOutput> setHidden(SetHotspotHiddenInput input);
}
