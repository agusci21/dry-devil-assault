import 'package:dry_devil/core/entities/router_audit_log_line.dart';
import 'package:dry_devil/core/entities/router_audit_tool.dart';
import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/integrations/router_admin/i_router_cli_audit.dart';
import 'package:dry_devil/integrations/router_admin/i_router_tool_detector.dart';
import 'package:dry_devil/modules/router_audit/entities/router_audit_result.dart';
import 'package:dry_devil/modules/router_audit/repositories/router_audit/i_router_audit_repository.dart';
import 'package:dry_devil/modules/router_audit/services/router_audit/i_router_audit_service.dart';
import 'package:dry_devil/modules/router_audit/services/router_audit/input_output/find_gateway/find_router_gateway_input.dart';
import 'package:dry_devil/modules/router_audit/services/router_audit/input_output/find_gateway/find_router_gateway_output.dart';
import 'package:dry_devil/modules/router_audit/services/router_audit/input_output/installed_tools/installed_router_tools_input.dart';
import 'package:dry_devil/modules/router_audit/services/router_audit/input_output/installed_tools/installed_router_tools_output.dart';
import 'package:dry_devil/modules/router_audit/services/router_audit/input_output/run_tool/run_router_tool_input.dart';
import 'package:dry_devil/modules/router_audit/services/router_audit/input_output/run_tool/run_router_tool_output.dart';

/// Servicio de auditoría de router por herramientas.
///
/// Sólo acepta el gateway privado detectado por el sistema.
final class RouterAuditService implements IRouterAuditService {
  RouterAuditService({
    required IRouterAuditRepository repository,
    required IRouterToolDetector toolDetector,
    required IRouterCliAudit cliAudit,
  }) : _repository = repository,
       _toolDetector = toolDetector,
       _cliAudit = cliAudit;

  final IRouterAuditRepository _repository;
  final IRouterToolDetector _toolDetector;
  final IRouterCliAudit _cliAudit;

  static const List<int> _ports = [80, 8080, 443, 8443];

  @override
  Future<FindRouterGatewayOutput> findGateway(
    FindRouterGatewayInput input,
  ) async {
    final result = await _repository.findGateway();
    return result.fold(
      onSuccess: FindRouterGatewaySuccess.new,
      onFailure: FindRouterGatewayFailed.new,
    );
  }

  @override
  Future<InstalledRouterToolsOutput> installedTools(
    InstalledRouterToolsInput input,
  ) async {
    try {
      final tools = await _toolDetector.detectAll();
      return InstalledRouterToolsSuccess(tools);
    } catch (_) {
      return const InstalledRouterToolsFailed(
        CouldNotExecute('router_tools_failed'),
      );
    }
  }

  @override
  Future<RunRouterToolOutput> runTool(
    RunRouterToolInput input, {
    required void Function(RouterAuditLogLine) onLog,
  }) async {
    if (!_isPrivateIpv4(input.gateway)) {
      return const RunRouterToolFailed(
        InvalidOperation('router_gateway_invalid'),
      );
    }

    final tool = input.tool;
    onLog(RouterAuditLogLine(text: 'Ejecutando ${tool.label}…'));

    return switch (tool) {
      RouterAuditTool.http ||
      RouterAuditTool.webdriver => _runIntegratedTool(input, onLog),
      RouterAuditTool.nmap ||
      RouterAuditTool.nuclei => _runCliTool(input, onLog),
      RouterAuditTool.hydra ||
      RouterAuditTool.routersploit ||
      RouterAuditTool.zap ||
      RouterAuditTool.openvas => const RunRouterToolFailed(
        InvalidOperation('router_tool_not_integrated'),
      ),
    };
  }

  Future<RunRouterToolOutput> _runIntegratedTool(
    RunRouterToolInput input,
    void Function(RouterAuditLogLine) onLog,
  ) async {
    final result = await _repository.audit(
      input.gateway,
      dictionary: input.dictionary,
      tool: input.tool,
    );
    return result.fold(
      onSuccess: (value) {
        final conclusive = value.panels.any(
          (panel) => panel.cracked || panel.accessibleWithoutAuth,
        );
        final summary = _integratedSummary(input.tool, conclusive);
        onLog(RouterAuditLogLine(text: summary));
        return RunRouterToolSuccess(
          result: value,
          summary: summary,
          conclusive: conclusive,
        );
      },
      onFailure: RunRouterToolFailed.new,
    );
  }

  Future<RunRouterToolOutput> _runCliTool(
    RunRouterToolInput input,
    void Function(RouterAuditLogLine) onLog,
  ) async {
    final timeout = input.tool == RouterAuditTool.nmap
        ? const Duration(seconds: 180)
        : const Duration(seconds: 240);
    final outcome = await _cliAudit.run(
      RouterCliAuditRequest(
        tool: input.tool,
        gateway: input.gateway,
        ports: _ports,
        timeout: timeout,
      ),
      onLine: onLog,
    );

    final error = outcome.error;
    if (error != null) {
      return RunRouterToolFailed(
        CouldNotExecute('router_tool_failed', details: error),
      );
    }

    onLog(RouterAuditLogLine(text: outcome.summary));
    final findings = [
      for (final finding in _dedupeFindings(outcome.findings))
        RouterAuditFinding(
          title: finding.title,
          detail: finding.detail,
          severity: _mapSeverity(finding.severity),
        ),
    ];
    final result = RouterAuditResult(
      gateway: input.gateway,
      vendor: null,
      panels: const [],
      findings: List.unmodifiable(findings),
      scannedAt: DateTime.now(),
    );
    return RunRouterToolSuccess(
      result: result,
      summary: outcome.summary,
      conclusive: outcome.conclusive,
    );
  }

  String _integratedSummary(RouterAuditTool tool, bool conclusive) {
    if (conclusive) return '${tool.label} encontró acceso al panel.';
    return '${tool.label} finalizó sin acceso al panel.';
  }

  Iterable<RouterCliAuditFinding> _dedupeFindings(
    List<RouterCliAuditFinding> findings,
  ) sync* {
    final seen = <(String, String)>{};
    for (final finding in findings) {
      if (seen.add((finding.title, finding.detail))) yield finding;
    }
  }

  RouterAuditSeverity _mapSeverity(RouterCliSeverity severity) {
    return switch (severity) {
      RouterCliSeverity.critical => RouterAuditSeverity.critical,
      RouterCliSeverity.warning => RouterAuditSeverity.warning,
      RouterCliSeverity.info => RouterAuditSeverity.info,
    };
  }
}

bool _isPrivateIpv4(String value) {
  final match = RegExp(r'^(\d{1,3})\.(\d{1,3})\.(\d{1,3})\.(\d{1,3})$')
      .firstMatch(value.trim());
  if (match == null) return false;
  final octets = [
    for (var index = 1; index <= 4; index++) int.parse(match.group(index)!),
  ];
  if (octets.any((octet) => octet > 255)) return false;
  final first = octets[0];
  final second = octets[1];
  return first == 10 ||
      (first == 172 && second >= 16 && second <= 31) ||
      (first == 192 && second == 168) ||
      (first == 169 && second == 254) ||
      (first == 100 && second >= 64 && second <= 127);
}
