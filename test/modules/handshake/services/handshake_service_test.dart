import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_session.dart';
import 'package:dry_devil/modules/handshake/entities/hcx_version.dart';
import 'package:dry_devil/modules/handshake/services/handshake/handshake_service.dart';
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

import '../handshake_test_helpers.dart';

void main() {
  test('checkEnvironment combines tools and root', () async {
    final repository = FakeHandshakeRepository();
    final service = HandshakeService(repository: repository);
    final output = await service.checkEnvironment(
      const CheckHandshakeEnvironmentInput(),
    );
    expect(output, isA<CheckHandshakeEnvironmentSuccess>());
    expect(
      (output as CheckHandshakeEnvironmentSuccess).isRoot,
      isTrue,
    );

    repository.toolsResult = const Failure(
      CouldNotExecute('missing'),
    );
    expect(
      await service.checkEnvironment(const CheckHandshakeEnvironmentInput()),
      isA<CheckHandshakeEnvironmentFailed>(),
    );

    repository.toolsResult = const Success(defaultToolInfo);
    repository.rootResult = const Failure(GenericError());
    expect(
      await service.checkEnvironment(const CheckHandshakeEnvironmentInput()),
      isA<CheckHandshakeEnvironmentFailed>(),
    );
  });

  test('listInterfaces maps both results', () async {
    final repository = FakeHandshakeRepository();
    final service = HandshakeService(repository: repository);
    final success = await service.listInterfaces(
      const ListWirelessInterfacesInput(),
    );
    expect(success, isA<ListWirelessInterfacesSuccess>());
    repository.interfacesResult = const Failure(GenericError());
    expect(
      await service.listInterfaces(const ListWirelessInterfacesInput()),
      isA<ListWirelessInterfacesFailed>(),
    );
  });

  test('scanAccessPoints maps both results', () async {
    final repository = FakeHandshakeRepository();
    final service = HandshakeService(repository: repository);
    repository.scanResult = Success(
      scanSessionFrom(FakeProcessHandle()),
    );
    final success = await service.scanAccessPoints(
      const ScanAccessPointsInput(
        version: HcxVersion.v7,
        interfaceName: 'wlan1',
      ),
    );
    expect(success, isA<ScanAccessPointsSuccess>());
    expect(repository.lastScanQuery?.interfaceName, 'wlan1');
    repository.scanResult = const Failure(GenericError());
    expect(
      await service.scanAccessPoints(
        const ScanAccessPointsInput(
          version: HcxVersion.v7,
          interfaceName: 'wlan1',
        ),
      ),
      isA<ScanAccessPointsFailed>(),
    );
  });

  test('startCapture maps both results', () async {
    final repository = FakeHandshakeRepository();
    final service = HandshakeService(repository: repository);
    repository.captureResult = Success(
      captureSessionFrom(FakeProcessHandle()),
    );
    final success = await service.startCapture(
      StartHandshakeCaptureInput(
        version: HcxVersion.v6,
        config: targetedConfig(),
        captureId: '7',
      ),
    );
    expect(success, isA<StartHandshakeCaptureSuccess>());
    expect(repository.lastCaptureQuery?.captureId, '7');
    repository.captureResult = const Failure(GenericError());
    expect(
      await service.startCapture(
        StartHandshakeCaptureInput(
          version: HcxVersion.v6,
          config: targetedConfig(),
          captureId: '7',
        ),
      ),
      isA<StartHandshakeCaptureFailed>(),
    );
  });

  test('finishCapture maps both results', () async {
    final repository = FakeHandshakeRepository();
    final service = HandshakeService(repository: repository);
    repository.conversionResult = const Success(
      HandshakeConversion.empty(),
    );
    final success = await service.finishCapture(
      const FinishHandshakeCaptureInput(
        pcapngPath: '/tmp/a.pcapng',
        hashPath: '/tmp/a.hc22000',
        targetBssid: 'aa',
      ),
    );
    expect(success, isA<FinishHandshakeCaptureSuccess>());
    expect(repository.lastFinishQuery?.targetBssid, 'aa');
    repository.conversionResult = const Failure(GenericError());
    expect(
      await service.finishCapture(
        const FinishHandshakeCaptureInput(
          pcapngPath: '/tmp/a.pcapng',
          hashPath: '/tmp/a.hc22000',
        ),
      ),
      isA<FinishHandshakeCaptureFailed>(),
    );
  });

  test('restoreManagedInterface maps both results', () async {
    final repository = FakeHandshakeRepository();
    final service = HandshakeService(repository: repository);
    final success = await service.restoreManagedInterface(
      const RestoreManagedInterfaceInput('wlan1'),
    );
    expect(success, isA<RestoreManagedInterfaceSuccess>());
    expect(repository.lastRestoreQuery?.interfaceName, 'wlan1');
    repository.restoreResult = const Failure(GenericError());
    expect(
      await service.restoreManagedInterface(
        const RestoreManagedInterfaceInput('wlan1'),
      ),
      isA<RestoreManagedInterfaceFailed>(),
    );
  });
}
