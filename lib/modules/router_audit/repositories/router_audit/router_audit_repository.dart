import 'package:dry_devil/core/entities/router_audit_tool.dart';
import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/integrations/router_admin/i_router_admin_probe.dart';
import 'package:dry_devil/integrations/router_admin/i_router_gateway_source.dart';
import 'package:dry_devil/modules/router_audit/entities/router_audit_result.dart';
import 'package:dry_devil/modules/router_audit/repositories/router_audit/i_router_audit_repository.dart';

/// Implementación de la auditoría de router.
///
/// El gateway sale siempre del sistema; nunca de un host escrito por el
/// operador. La sonda es de sólo lectura.
final class RouterAuditRepository implements IRouterAuditRepository {
  RouterAuditRepository({
    required IRouterGatewaySource gatewaySource,
    required IRouterAdminProbe probe,
  }) : _gatewaySource = gatewaySource,
       _probe = probe;

  final IRouterGatewaySource _gatewaySource;
  final IRouterAdminProbe _probe;

  @override
  Future<Result<String>> findGateway() async {
    try {
      final gateway = await _gatewaySource.defaultGateway();
      if (gateway == null || gateway.trim().isEmpty) {
        return const Failure<String>(NotFound('router_gateway_unavailable'));
      }
      return Success(gateway.trim());
    } catch (error) {
      return Failure<String>(
        CouldNotExecute('router_gateway_unavailable', details: '$error'),
      );
    }
  }

  @override
  Future<Result<RouterAuditResult>> audit(
    String gateway, {
    List<String> dictionary = const [],
    RouterAuditTool tool = RouterAuditTool.http,
  }) async {
    final policy = tool.probePolicy;
    if (policy == null) {
      return const Failure<RouterAuditResult>(
        InvalidOperation('router_tool_not_supported'),
      );
    }
    try {
      final raw = await _probe.probe(
        gateway,
        dictionary: dictionary,
        policy: policy,
      );
      return Success(_map(raw, tool));
    } catch (error) {
      return Failure<RouterAuditResult>(
        CouldNotExecute('router_audit_failed', details: '$error'),
      );
    }
  }

  RouterAuditResult _map(RouterAdminProbeRaw raw, RouterAuditTool tool) {
    final panels = [
      for (final panel in raw.panels)
        RouterAuditPanel(
          port: panel.port,
          secure: panel.secure,
          statusCode: panel.statusCode,
          server: panel.server,
          title: panel.title,
          loginForm: panel.loginForm,
          basicAuth: panel.basicAuth,
          accessibleWithoutAuth: panel.accessibleWithoutAuth,
          authenticationUndetermined: panel.authenticationUndetermined,
          cracked: panel.cracked,
          crackedUser: panel.crackedUser,
          crackedMethod: panel.crackedMethod,
          credentialAttempts: panel.credentialAttempts,
          bruteForceUnsupported: panel.bruteForceUnsupported,
          error: panel.error,
        ),
    ];
    return RouterAuditResult(
      gateway: raw.gateway,
      vendor: raw.vendor,
      panels: List.unmodifiable(panels),
      findings: List.unmodifiable(
        _findings(raw.gateway, raw.vendor, panels, tool),
      ),
      scannedAt: DateTime.now(),
    );
  }

  List<RouterAuditFinding> _findings(
    String gateway,
    String? vendor,
    List<RouterAuditPanel> panels,
    RouterAuditTool tool,
  ) {
    final findings = <RouterAuditFinding>[];
    if (vendor != null) {
      findings.add(
        RouterAuditFinding(
          title: 'Fabricante detectado',
          detail: vendor,
          severity: RouterAuditSeverity.info,
        ),
      );
    }
    if (panels.isEmpty) {
      findings.add(
        const RouterAuditFinding(
          title: 'Sin panel detectado',
          detail:
              'No respondieron los puertos habituales (80, 8080, 443, 8443). '
              'Puede estar en otro puerto o inaccesible desde esta red.',
          severity: RouterAuditSeverity.warning,
        ),
      );
    }
    for (final panel in panels) {
      final origin =
          '${panel.secure ? 'https' : 'http'}://$gateway:'
          '${panel.port}';
      if (panel.error != null) {
        findings.add(
          RouterAuditFinding(
            title: 'Error al consultar $origin',
            detail: panel.error!,
            severity: RouterAuditSeverity.warning,
          ),
        );
        continue;
      }
      if (panel.cracked) {
        findings.add(
          RouterAuditFinding(
            title: 'Contraseña débil en $origin',
            detail:
                'Se pudo acceder con el usuario ${panel.crackedUser} usando '
                '${panel.crackedMethod}. La contraseña no es segura; cambiala '
                'ahora. Por seguridad no se muestra.',
            severity: RouterAuditSeverity.critical,
          ),
        );
      }
      if (panel.bruteForceUnsupported) {
        final attempted = panel.credentialAttempts > 0
            ? 'Se probaron ${panel.credentialAttempts} credenciales con '
                  'WebDriver sin éxito. '
            : tool.usesBrowser
            ? 'WebDriver no pudo abrir una sesión; revisá '
                  'chromedriver/Chromium. '
            : 'El motor HTTP no puede renderizar este login. ';
        findings.add(
          RouterAuditFinding(
            title: 'Login dinámico en $origin',
            detail:
                '${attempted}Siguiente paso, con '
                'autorización: RouterSploit, otra herramienta de navegador o '
                'revisión manual.',
            severity: RouterAuditSeverity.warning,
          ),
        );
      }
      if (panel.accessibleWithoutAuth) {
        findings.add(
          RouterAuditFinding(
            title: 'Panel sin autenticación en $origin',
            detail:
                'El panel respondió sin pedir credenciales. Restringí el '
                'acceso a la LAN o activá autenticación.',
            severity: RouterAuditSeverity.critical,
          ),
        );
      }
      if (panel.authenticationUndetermined && !panel.bruteForceUnsupported) {
        findings.add(
          RouterAuditFinding(
            title: 'Autenticación no determinada en $origin',
            detail:
                'El panel respondió HTTP ${panel.statusCode}, pero el login '
                'puede cargarse por JavaScript. No se puede concluir que no '
                'tenga contraseña. Revisalo manualmente.',
            severity: RouterAuditSeverity.warning,
          ),
        );
      }
      if (panel.basicAuth && !panel.cracked) {
        findings.add(
          RouterAuditFinding(
            title: 'HTTP Basic en $origin',
            detail:
                'Se probaron ${panel.credentialAttempts} credenciales '
                'débiles sin éxito.',
            severity: RouterAuditSeverity.warning,
          ),
        );
      }
      if (panel.loginForm && !panel.cracked && !panel.bruteForceUnsupported) {
        findings.add(
          RouterAuditFinding(
            title: 'Formulario de login en $origin',
            detail:
                'Se probaron ${panel.credentialAttempts} credenciales del '
                'fabricante y del diccionario común sin éxito.',
            severity: RouterAuditSeverity.info,
          ),
        );
      }
      if (panel.statusCode == 401 && !panel.basicAuth) {
        findings.add(
          RouterAuditFinding(
            title: 'Autenticación no Basic en $origin',
            detail:
                'El panel pide autenticación con otro esquema; no se probaron '
                'credenciales automáticamente.',
            severity: RouterAuditSeverity.warning,
          ),
        );
      }
      if (!panel.cracked &&
          !panel.accessibleWithoutAuth &&
          !panel.authenticationUndetermined &&
          !panel.basicAuth &&
          !panel.loginForm &&
          panel.statusCode != null) {
        findings.add(
          RouterAuditFinding(
            title: 'Panel detectado en $origin',
            detail:
                'HTTP ${panel.statusCode}'
                '${panel.server == null ? '' : ' · ${panel.server}'}'
                '${panel.title == null ? '' : ' · ${panel.title}'}',
            severity: RouterAuditSeverity.info,
          ),
        );
      }
    }
    findings.add(
      const RouterAuditFinding(
        title: 'Auditoría de sólo lectura',
        detail:
            'No se modificó la configuración ni se explotaron '
            'vulnerabilidades.',
        severity: RouterAuditSeverity.info,
      ),
    );
    return findings;
  }
}
