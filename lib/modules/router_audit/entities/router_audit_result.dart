import 'package:equatable/equatable.dart';

/// Severidad de un hallazgo de auditoría del router.
enum RouterAuditSeverity { info, warning, critical }

/// Resultado de un panel HTTP/HTTPS detectado en el gateway.
final class RouterAuditPanel extends Equatable {
  const RouterAuditPanel({
    required this.port,
    required this.secure,
    this.statusCode,
    this.server,
    this.title,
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

  /// El HTML contiene un campo de contraseña (login por formulario).
  final bool loginForm;

  /// El servidor pidió autenticación HTTP Basic.
  final bool basicAuth;

  /// Respondió sin pedir autenticación con evidencia suficiente.
  final bool accessibleWithoutAuth;

  /// El panel respondió pero no se pudo determinar si pide login.
  final bool authenticationUndetermined;

  /// Se encontró una credencial válida. La contraseña no se conserva.
  final bool cracked;
  final String? crackedUser;
  final String? crackedMethod;
  final int credentialAttempts;

  /// Login dinámico que no se pudo automatizar.
  final bool bruteForceUnsupported;

  final String? error;

  @override
  List<Object?> get props => [
    port,
    secure,
    statusCode,
    server,
    title,
    loginForm,
    basicAuth,
    accessibleWithoutAuth,
    authenticationUndetermined,
    cracked,
    crackedUser,
    crackedMethod,
    credentialAttempts,
    bruteForceUnsupported,
    error,
  ];
}

/// Hallazgo legible para la pantalla de auditoría.
final class RouterAuditFinding extends Equatable {
  const RouterAuditFinding({
    required this.title,
    required this.detail,
    required this.severity,
  });

  final String title;
  final String detail;
  final RouterAuditSeverity severity;

  @override
  List<Object?> get props => [title, detail, severity];
}

/// Resultado completo de la auditoría de sólo lectura del gateway.
final class RouterAuditResult extends Equatable {
  const RouterAuditResult({
    required this.gateway,
    required this.vendor,
    required this.panels,
    required this.findings,
    required this.scannedAt,
  });

  final String gateway;
  final String? vendor;
  final List<RouterAuditPanel> panels;
  final List<RouterAuditFinding> findings;
  final DateTime scannedAt;

  /// Combina varios resultados parciales en uno sólo.
  ///
  /// Devuelve `null` si [results] está vacío. Los paneles se unen por
  /// `(port, secure)` preservando el orden de primera aparición; al fusionar
  /// dos paneles nunca se pierde un hallazgo positivo (panel crackeado o
  /// accesible sin autenticación) por uno posterior con más intentos pero sin
  /// ese hallazgo. Los hallazgos se deduplican por `title`: se conserva el de
  /// mayor severidad y, si empatan, el último.
  static RouterAuditResult? mergeRouterAuditResults(
    List<RouterAuditResult> results,
  ) {
    if (results.isEmpty) return null;

    final panels = <RouterAuditPanel>[];
    final panelIndex = <(int, bool), int>{};
    final findings = <RouterAuditFinding>[];
    final findingIndex = <String, int>{};
    String? vendor;
    var gateway = results.first.gateway;
    var scannedAt = results.first.scannedAt;

    for (final result in results) {
      gateway = result.gateway;
      if (result.vendor != null) vendor = result.vendor;
      if (result.scannedAt.isAfter(scannedAt)) scannedAt = result.scannedAt;

      for (final panel in result.panels) {
        final key = (panel.port, panel.secure);
        final existing = panelIndex[key];
        if (existing == null) {
          panelIndex[key] = panels.length;
          panels.add(panel);
        } else {
          panels[existing] = _mergePanel(panels[existing], panel);
        }
      }

      for (final finding in result.findings) {
        final existing = findingIndex[finding.title];
        if (existing == null) {
          findingIndex[finding.title] = findings.length;
          findings.add(finding);
        } else if (_severityRank(finding.severity) >=
            _severityRank(findings[existing].severity)) {
          findings[existing] = finding;
        }
      }
    }

    return RouterAuditResult(
      gateway: gateway,
      vendor: vendor,
      panels: List.unmodifiable(panels),
      findings: List.unmodifiable(findings),
      scannedAt: scannedAt,
    );
  }

  static RouterAuditPanel _mergePanel(
    RouterAuditPanel old,
    RouterAuditPanel next,
  ) {
    if (old.cracked && !next.cracked) return old;
    if (next.cracked && !old.cracked) return next;
    if (old.accessibleWithoutAuth && !next.accessibleWithoutAuth) return old;
    if (next.accessibleWithoutAuth && !old.accessibleWithoutAuth) return next;
    if (old.error != null && next.error == null) return next;
    if (next.error == null &&
        next.credentialAttempts > old.credentialAttempts) {
      return next;
    }
    return old;
  }

  static int _severityRank(RouterAuditSeverity severity) {
    return switch (severity) {
      RouterAuditSeverity.info => 0,
      RouterAuditSeverity.warning => 1,
      RouterAuditSeverity.critical => 2,
    };
  }

  @override
  List<Object?> get props => [gateway, vendor, panels, findings, scannedAt];
}
