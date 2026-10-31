/// Resultado normalizado de una llamada a la API de Bettercap.
///
/// El cliente HTTP nunca lanza excepciones por fallos de red o de protocolo:
/// devuelve siempre un [BettercapApiResult] tipado.
sealed class BettercapApiResult {
  const BettercapApiResult();
}

/// Respuesta correcta con el cuerpo ya decodificado (JSON, texto o `null`).
final class BettercapApiOk extends BettercapApiResult {
  const BettercapApiOk(this.body);

  /// Cuerpo decodificado: `Map`, `List`, `String`, `num`, `bool` o `null`.
  final Object? body;
}

/// Categoría del fallo de la API.
enum BettercapApiErrorKind {
  connection,
  timeout,
  unauthorized,
  badRequest,
  server,
  malformed,
}

/// Respuesta fallida con la categoría, el status HTTP (si lo hubo) y un
/// mensaje apto para logs/diagnóstico (nunca para mostrar tal cual al usuario).
final class BettercapApiError extends BettercapApiResult {
  const BettercapApiError(this.kind, {this.status, this.message = ''});

  final BettercapApiErrorKind kind;
  final int? status;
  final String message;

  @override
  String toString() =>
      'BettercapApiError(${kind.name}, status: $status, message: $message)';
}

/// Cliente HTTP loopback de la API REST de Bettercap.
abstract interface class IBettercapApiClient {
  /// `GET /api/session/<path>` con Basic Auth.
  Future<BettercapApiResult> get(String path);

  /// `POST /api/session` con `{"cmd": "<command>"}` y Basic Auth.
  Future<BettercapApiResult> postCommand(String command);

  /// Libera el `HttpClient` subyacente (conexiones cerradas a la fuerza).
  Future<void> close();
}

/// Crea clientes HTTP ligados al puerto y credenciales de un motor concreto.
abstract interface class IBettercapApiClientFactory {
  IBettercapApiClient create({
    required int port,
    required String username,
    required String password,
  });
}
