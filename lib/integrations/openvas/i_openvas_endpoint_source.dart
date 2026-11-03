import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/openvas/entities/openvas_endpoint.dart';

/// Fuente persistente del endpoint OpenVAS elegido por el operador.
///
/// El bridge no usa autenticación, así que aquí solo viaja host, puerto y modo.
abstract interface class IOpenVasEndpointSource {
  /// Lee el endpoint guardado; `Success(null)` si todavía no se eligió uno.
  Future<Result<OpenVasEndpoint?>> read();

  /// Guarda el endpoint elegido, o lo borra cuando [endpoint] es `null`.
  Future<Result<void>> save(OpenVasEndpoint? endpoint);
}
