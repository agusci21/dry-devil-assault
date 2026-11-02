import 'package:dry_devil/core/entities/router_probe_policy.dart';

/// Datos crudos de un panel de administración detectado.
final class RouterAdminPanelRaw {
  const RouterAdminPanelRaw({
    required this.port,
    required this.secure,
    this.statusCode,
    this.server,
    this.title,
    this.vendor,
    this.loginForm = false,
    this.basicAuth = false,
    this.accessibleWithoutAuth = false,
    this.authenticationUndetermined = false,
    this.cracked = false,
    this.crackedUser,
    this.crackedMethod,
    this.credentialAttempts = 0,
    this.bruteForceUnsupported = false,
    this.error,
  });

  final int port;
  final bool secure;
  final int? statusCode;
  final String? server;
  final String? title;
  final String? vendor;
  final bool loginForm;
  final bool basicAuth;
  final bool accessibleWithoutAuth;

  /// La página respondió 200 pero no se pudo determinar si pide login
  /// (por ejemplo, una SPA que renderiza el formulario por JavaScript).
  final bool authenticationUndetermined;

  final bool cracked;
  final String? crackedUser;
  final String? crackedMethod;
  final int credentialAttempts;
  final bool bruteForceUnsupported;
  final String? error;
}

/// Resultado crudo de la sonda del gateway.
final class RouterAdminProbeRaw {
  const RouterAdminProbeRaw({
    required this.gateway,
    required this.vendor,
    required this.panels,
  });

  final String gateway;
  final String? vendor;
  final List<RouterAdminPanelRaw> panels;
}

/// Sonda HTTP/HTTPS de sólo lectura contra el gateway.
abstract interface class IRouterAdminProbe {
  /// Nunca modifica la configuración del router ni sigue enlaces de acciones.
  Future<RouterAdminProbeRaw> probe(
    String gateway, {
    List<String> dictionary = const [],
    RouterProbePolicy policy = const RouterProbePolicy(),
  });
}
