/// Parser puro del QR de pareo de la control API.
///
/// No hace I/O ni resuelve DNS: solo valida el enlace y separa host, puerto,
/// TLS y token. Un enlace inválido devuelve `null`; nunca lanza.
library;

/// Datos mínimos para alcanzar el listener HTTP/WS de otro Dry Devil.
final class PairingLink {
  const PairingLink({
    required this.host,
    required this.port,
    required this.tls,
    required this.token,
  });

  final String host;
  final int port;
  final bool tls;

  /// Token del control API. Nunca se registra en logs.
  final String token;

  /// URI canónica `drydevil://pair?v=1&host=…&port=…&tls=…&token=…`.
  String toPairingUri() {
    final query = <String, String>{
      'v': '1',
      'host': host,
      'port': '$port',
      'tls': tls ? '1' : '0',
      'token': token,
    };
    final encoded = query.entries
        .map((entry) => '${entry.key}=${Uri.encodeQueryComponent(entry.value)}')
        .join('&');
    return 'drydevil://pair?$encoded';
  }

  @override
  String toString() =>
      'PairingLink(host: $host, port: $port, tls: $tls, token: ***)';
}

/// Acepta la URI del QR y, como fallback, las URLs HTTP/WS documentadas por el
/// control API.
PairingLink? parsePairingUri(String raw) {
  final value = raw.trim();
  if (value.isEmpty) return null;
  final uri = Uri.tryParse(value);
  if (uri == null) return null;

  switch (uri.scheme.toLowerCase()) {
    case 'drydevil':
      return _parsePairUri(uri);
    case 'http':
    case 'https':
    case 'ws':
    case 'wss':
      return _parseFallbackUri(uri);
    default:
      return null;
  }
}

PairingLink? _parsePairUri(Uri uri) {
  if (uri.host.toLowerCase() != 'pair') return null;
  final version = uri.queryParameters['v'];
  if (version != null && version != '1') return null;

  final host = _validHost(uri.queryParameters['host']);
  final port = _validPort(uri.queryParameters['port']);
  final token = _validToken(uri.queryParameters['token']);
  final tls = _validTls(uri.queryParameters['tls'] ?? '0');
  if (host == null || port == null || token == null || tls == null) return null;

  return PairingLink(host: host, port: port, tls: tls, token: token);
}

PairingLink? _parseFallbackUri(Uri uri) {
  final scheme = uri.scheme.toLowerCase();
  final tls = scheme == 'https' || scheme == 'wss';
  final host = _validHost(uri.host);
  final token = _validToken(uri.queryParameters['token']);
  if (host == null || token == null) return null;

  final port = uri.hasPort ? uri.port : (tls ? 443 : 80);
  if (port < 1 || port > 65535) return null;

  return PairingLink(host: host, port: port, tls: tls, token: token);
}

String? _validHost(String? raw) {
  final value = raw?.trim();
  if (value == null || value.isEmpty) return null;
  if (RegExp(r'[\s/\\?#]').hasMatch(value)) return null;
  return value;
}

int? _validPort(String? raw) {
  final value = raw?.trim();
  if (value == null || value.isEmpty) return null;
  final port = int.tryParse(value);
  if (port == null || port < 1 || port > 65535) return null;
  return port;
}

String? _validToken(String? raw) {
  final value = raw?.trim();
  return value == null || value.isEmpty ? null : value;
}

bool? _validTls(String raw) {
  return switch (raw.trim().toLowerCase()) {
    '1' || 'true' => true,
    '0' || 'false' => false,
    _ => null,
  };
}
