import 'package:dry_devil/core/entities/router_audit_tool.dart';
import 'package:dry_devil/integrations/router_admin/i_router_tool_detector.dart';
import 'package:dry_devil/modules/software/entities/router_optional_software.dart';
import 'package:dry_devil/modules/software/entities/software_tool.dart';
import 'package:dry_devil/modules/software/repositories/software/i_software_repository.dart';
import 'package:dry_devil/modules/software/services/software/i_software_service.dart';
import 'package:dry_devil/modules/software/services/software/input_output/check_software/check_software_input.dart';
import 'package:dry_devil/modules/software/services/software/input_output/check_software/check_software_output.dart';
import 'package:dry_devil/modules/software/services/software/input_output/install_software/install_software_input.dart';
import 'package:dry_devil/modules/software/services/software/input_output/install_software/install_software_output.dart';

/// `ISoftwareService` implementation.
final class SoftwareService implements ISoftwareService {
  SoftwareService({
    required ISoftwareRepository repository,
    IRouterToolDetector? routerToolDetector,
  }) : _repository = repository,
       _routerToolDetector = routerToolDetector;

  final ISoftwareRepository _repository;
  final IRouterToolDetector? _routerToolDetector;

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
    return CheckSoftwareSuccess(await _withOptionalRouterTools(report));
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
    return InstallSoftwareSuccess(await _withOptionalRouterTools(report));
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
