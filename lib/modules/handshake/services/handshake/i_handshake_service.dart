import 'package:dry_devil/modules/handshake/services/handshake/input_output/check_environment/check_environment_input.dart';
import 'package:dry_devil/modules/handshake/services/handshake/input_output/check_environment/check_environment_output.dart';
import 'package:dry_devil/modules/handshake/services/handshake/input_output/finish_capture/finish_capture_input.dart';
import 'package:dry_devil/modules/handshake/services/handshake/input_output/finish_capture/finish_capture_output.dart';
import 'package:dry_devil/modules/handshake/services/handshake/input_output/list_interfaces/list_interfaces_input.dart';
import 'package:dry_devil/modules/handshake/services/handshake/input_output/list_interfaces/list_interfaces_output.dart';
import 'package:dry_devil/modules/handshake/services/handshake/input_output/restore_interface/restore_interface_input.dart';
import 'package:dry_devil/modules/handshake/services/handshake/input_output/restore_interface/restore_interface_output.dart';
import 'package:dry_devil/modules/handshake/services/handshake/input_output/scan_access_points/scan_access_points_input.dart';
import 'package:dry_devil/modules/handshake/services/handshake/input_output/scan_access_points/scan_access_points_output.dart';
import 'package:dry_devil/modules/handshake/services/handshake/input_output/start_capture/start_capture_input.dart';
import 'package:dry_devil/modules/handshake/services/handshake/input_output/start_capture/start_capture_output.dart';

/// Feature service: normalizes repository results into typed outputs.
abstract interface class IHandshakeService {
  Future<CheckHandshakeEnvironmentOutput> checkEnvironment(
    CheckHandshakeEnvironmentInput input,
  );

  Future<ListWirelessInterfacesOutput> listInterfaces(
    ListWirelessInterfacesInput input,
  );

  Future<ScanAccessPointsOutput> scanAccessPoints(
    ScanAccessPointsInput input,
  );

  Future<StartHandshakeCaptureOutput> startCapture(
    StartHandshakeCaptureInput input,
  );

  Future<FinishHandshakeCaptureOutput> finishCapture(
    FinishHandshakeCaptureInput input,
  );

  Future<RestoreManagedInterfaceOutput> restoreManagedInterface(
    RestoreManagedInterfaceInput input,
  );
}
