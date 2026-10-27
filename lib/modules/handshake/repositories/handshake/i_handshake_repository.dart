import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_session.dart';
import 'package:dry_devil/modules/handshake/entities/handshake_tool_info.dart';
import 'package:dry_devil/modules/handshake/entities/wireless_interface.dart';
import 'package:dry_devil/modules/handshake/repositories/handshake/query/handshake_queries.dart';

/// Access to the native capture/scan boundaries.
abstract interface class IHandshakeRepository {
  Future<Result<HandshakeToolInfo>> detectEnvironment();

  Future<Result<bool>> isRoot();

  Future<Result<List<WirelessInterface>>> listInterfaces();

  Future<Result<HandshakeScanSession>> startScan(StartHandshakeScanQuery query);

  Future<Result<HandshakeSession>> startCapture(
    StartHandshakeCaptureQuery query,
  );

  Future<Result<HandshakeConversion>> finishCapture(
    FinishHandshakeCaptureQuery query,
  );

  Future<Result<InterfaceRestoreResult>> restoreManagedInterface(
    RestoreManagedInterfaceQuery query,
  );
}
