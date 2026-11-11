import 'package:dry_devil/core/entities/router_audit_tool.dart';
import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/integrations/audit_tools/i_audit_tool_installer.dart';
import 'package:dry_devil/integrations/router_admin/i_router_tool_detector.dart';
import 'package:dry_devil/modules/software/entities/audit_tool.dart';
import 'package:dry_devil/modules/software/entities/router_optional_software.dart';
import 'package:dry_devil/modules/software/entities/software_tool.dart';
import 'package:dry_devil/modules/software/repositories/software/i_software_repository.dart';
import 'package:dry_devil/modules/software/services/software/i_software_service.dart';
import 'package:dry_devil/modules/software/services/software/input_output/check_software/check_software_input.dart';
import 'package:dry_devil/modules/software/services/software/input_output/check_software/check_software_output.dart';
import 'package:dry_devil/modules/software/services/software/input_output/install_audit_tools/install_audit_tools_input.dart';
import 'package:dry_devil/modules/software/services/software/input_output/install_audit_tools/install_audit_tools_output.dart';
import 'package:dry_devil/modules/software/services/software/input_output/install_software/install_software_input.dart';
import 'package:dry_devil/modules/software/services/software/input_output/install_software/install_software_output.dart';

/// `ISoftwareService` implementation.
final class SoftwareService implements ISoftwareService {
  SoftwareService({
    required ISoftwareRepository repository,
    IRouterToolDetector? routerToolDetector,
    IAuditToolInstaller? auditToolInstaller,
  }) : _repository = repository,
       _routerToolDetector = routerToolDetector,
       _auditToolInstaller = auditToolInstaller;

  final ISoftwareRepository _repository;
  final IRouterToolDetector? _routerToolDetector;
  final IAuditToolInstaller? _auditToolInstaller;

  /// Router Audit tools shown as optional, in display order.
  static const _optionalRouterTools = [
    RouterAuditTool.nuclei,
    RouterAuditTool.webdriver,
    RouterAuditTool.hydra,
    RouterAuditTool.routersploit,
    RouterAuditTool.zap,
    RouterAuditTool.openvas,
  ];

  @override
  Future<CheckSoftwareOutput> check(CheckSoftwareInput input) async {
    final result = await _repository.check();
    final report = result.valueOrNull;
    if (report == null) {
      return CheckSoftwareFailed(result.errorOrNull!);
    }
    return CheckSoftwareSuccess(await _enrich(report));
  }

  @override
  Future<InstallSoftwareOutput> install(InstallSoftwareInput input) async {
    final result = await _repository.install(
      InstallSoftwareQuery(input.packages),
    );
    final report = result.valueOrNull;
    if (report == null) {
      return InstallSoftwareFailed(result.errorOrNull!);
    }
    return InstallSoftwareSuccess(await _enrich(report));
  }

  @override
  Future<InstallAuditToolsOutput> installAuditTools(
    InstallAuditToolsInput input,
  ) async {
    final installer = _auditToolInstaller;
    if (installer == null) {
      return const InstallAuditToolsFailed(
        CouldNotExecute('audit_tool_installer_not_configured'),
      );
    }
    final installed = await installer.install(input.tools);
    final auditTools = installed.valueOrNull;
    if (auditTools == null) {
      return InstallAuditToolsFailed(
        installed.errorOrNull ?? const GenericError(),
      );
    }
    final base = await _repository.check();
    final report = base.valueOrNull;
    if (report == null) {
      return InstallAuditToolsFailed(base.errorOrNull!);
    }
    return InstallAuditToolsSuccess(
      await _withOptionalRouterTools(report.copyWith(auditTools: auditTools)),
    );
  }

  /// Agrega las herramientas opcionales y descargables sin romper el reporte
  /// base cuando una sonda falla.
  Future<SoftwareReport> _enrich(SoftwareReport report) async {
    final withRouter = await _withOptionalRouterTools(report);
    return _withAuditTools(withRouter);
  }

  Future<SoftwareReport> _withAuditTools(SoftwareReport report) async {
    final installer = _auditToolInstaller;
    if (installer == null) return report;
    final result = await installer.check();
    final auditTools = result.valueOrNull;
    if (auditTools != null) {
      return report.copyWith(auditTools: auditTools);
    }
    return report.copyWith(
      auditTools: [
        for (final id in AuditToolId.values)
          AuditToolStatus.missing(
            id,
            detail: 'No se pudo detectar en este equipo.',
          ),
      ],
    );
  }

  Future<SoftwareReport> _withOptionalRouterTools(SoftwareReport report) async {
    final detector = _routerToolDetector;
    if (detector == null) return report;
    try {
      final detected = await detector.detectAll();
      final optional = [
        for (final tool in _optionalRouterTools)
          RouterOptionalSoftware(
            tool: tool,
            installed: detected[tool]?.installed ?? false,
          ),
      ];
      return report.copyWith(optionalRouterTools: List.unmodifiable(optional));
    } catch (_) {
      return report;
    }
  }
}
