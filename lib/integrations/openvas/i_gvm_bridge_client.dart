import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/openvas/entities/gvm_server.dart';

/// Cliente HTTP del bridge OpenVAS (`deploy/openvas/bridge/app.py`).
///
/// Todas las operaciones devuelven [Result] con errores normalizados; nunca
/// lanzan excepciones de control. El bridge no usa autenticación.
abstract interface class IGvmBridgeClient {
  /// `GET /health` del servidor indicado.
  Future<Result<GvmHealth>> health(GvmServer server);

  /// `POST /api/scans` con el target solicitado.
  Future<Result<GvmScanSnapshot>> createScan(GvmServer server, String target);

  /// `GET /api/scans/{id}`.
  Future<Result<GvmScanSnapshot>> scanStatus(GvmServer server, String scanId);

  /// `GET /api/scans/{id}/report`.
  Future<Result<List<GvmReportFinding>>> report(
    GvmServer server,
    String scanId,
  );

  /// `POST /api/scans/{id}/cancel`.
  Future<Result<void>> cancel(GvmServer server, String scanId);

  /// `DELETE /api/scans/{id}`.
  Future<Result<void>> delete(GvmServer server, String scanId);
}
