/// Obtiene el gateway IPv4 por defecto del equipo.
abstract interface class IRouterGatewaySource {
  /// Devuelve la IPv4 del gateway, o `null` si no se pudo detectar.
  Future<String?> defaultGateway();
}
