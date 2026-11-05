import 'package:dry_devil/modules/remote_control/services/remote_access/input_output/read_remote_access/read_remote_access_input.dart';
import 'package:dry_devil/modules/remote_control/services/remote_access/input_output/read_remote_access/read_remote_access_output.dart';
import 'package:dry_devil/modules/remote_control/services/remote_access/input_output/regenerate_token/regenerate_token_input.dart';
import 'package:dry_devil/modules/remote_control/services/remote_access/input_output/regenerate_token/regenerate_token_output.dart';
import 'package:dry_devil/modules/remote_control/services/remote_access/input_output/set_remote_access/set_remote_access_input.dart';
import 'package:dry_devil/modules/remote_control/services/remote_access/input_output/set_remote_access/set_remote_access_output.dart';

/// Casos de uso de la API de control remoto por WiFi.
abstract interface class IRemoteAccessService {
  Future<ReadRemoteAccessOutput> read(ReadRemoteAccessInput input);

  Future<SetRemoteAccessOutput> set(SetRemoteAccessInput input);

  Future<RegenerateTokenOutput> regenerateToken(RegenerateTokenInput input);
}
