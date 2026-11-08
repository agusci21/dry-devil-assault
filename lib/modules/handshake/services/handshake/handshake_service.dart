import 'package:dry_devil/modules/handshake/repositories/handshake/i_handshake_repository.dart';
import 'package:dry_devil/modules/handshake/repositories/handshake/query/handshake_queries.dart';
import 'package:dry_devil/modules/handshake/services/handshake/i_handshake_service.dart';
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

/// `IHandshakeService` implementation.
final class HandshakeService implements IHandshakeService {
  HandshakeService({required IHandshakeRepository repository})
    : _repository = repository;

  final IHandshakeRepository _repository;

  @override
  Future<CheckHandshakeEnvironmentOutput> checkEnvironment(
    CheckHandshakeEnvironmentInput input,
  ) async {
    final tools = await _repository.detectEnvironment();
    if (tools.isFailure) {
      return CheckHandshakeEnvironmentFailed(tools.errorOrNull!);
    }
    final root = await _repository.isRoot();
    if (root.isFailure) {
      return CheckHandshakeEnvironmentFailed(root.errorOrNull!);
    }
    return CheckHandshakeEnvironmentSuccess(
      toolInfo: tools.valueOrNull!,
      isRoot: root.valueOrNull!,
    );
  }

  @override
  Future<ListWirelessInterfacesOutput> listInterfaces(
    ListWirelessInterfacesInput input,
  ) async {
    final result = await _repository.listInterfaces();
    return result.fold(
      onSuccess: ListWirelessInterfacesSuccess.new,
      onFailure: ListWirelessInterfacesFailed.new,
    );
  }

  @override
  Future<ScanAccessPointsOutput> scanAccessPoints(
    ScanAccessPointsInput input,
  ) async {
    final result = await _repository.startScan(
      StartHandshakeScanQuery(
        backend: input.backend,
        interfaceName: input.interfaceName,
      ),
    );
    return result.fold(
      onSuccess: ScanAccessPointsSuccess.new,
      onFailure: ScanAccessPointsFailed.new,
    );
  }

  @override
  Future<StartHandshakeCaptureOutput> startCapture(
    StartHandshakeCaptureInput input,
  ) async {
    final result = await _repository.startCapture(
      StartHandshakeCaptureQuery(
        backend: input.backend,
        config: input.config,
        captureId: input.captureId,
      ),
    );
    return result.fold(
      onSuccess: StartHandshakeCaptureSuccess.new,
      onFailure: StartHandshakeCaptureFailed.new,
    );
  }

  @override
  Future<FinishHandshakeCaptureOutput> finishCapture(
    FinishHandshakeCaptureInput input,
  ) async {
    final result = await _repository.finishCapture(
      FinishHandshakeCaptureQuery(
        backend: input.backend,
        interfaceName: input.interfaceName,
        pcapngPath: input.pcapngPath,
        hashPath: input.hashPath,
        monitorInterface: input.monitorInterface,
        targetBssid: input.targetBssid,
        canConvert: input.canConvert,
        keepRawCapture: input.keepRawCapture,
      ),
    );
    return result.fold(
      onSuccess: FinishHandshakeCaptureSuccess.new,
      onFailure: FinishHandshakeCaptureFailed.new,
    );
  }

  @override
  Future<RestoreManagedInterfaceOutput> restoreManagedInterface(
    RestoreManagedInterfaceInput input,
  ) async {
    final result = await _repository.restoreManagedInterface(
      RestoreManagedInterfaceQuery(input.interfaceName),
    );
    return result.fold(
      onSuccess: RestoreManagedInterfaceSuccess.new,
      onFailure: RestoreManagedInterfaceFailed.new,
    );
  }
}
