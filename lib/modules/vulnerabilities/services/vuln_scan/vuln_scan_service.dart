import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/integrations/openvas/i_gvm_bridge_client.dart';
import 'package:dry_devil/integrations/openvas/i_openvas_endpoint_source.dart';
import 'package:dry_devil/modules/nmap/services/report_parser/i_nmap_report_parser.dart';
import 'package:dry_devil/modules/nmap/services/report_parser/input_output/parse_nmap_report_input.dart';
import 'package:dry_devil/modules/nmap/services/report_parser/input_output/parse_nmap_report_output.dart';
import 'package:dry_devil/modules/openvas/entities/gvm_server.dart';
import 'package:dry_devil/modules/vulnerabilities/entities/vuln_tool.dart';
import 'package:dry_devil/modules/vulnerabilities/repositories/vuln_scan/i_vuln_scan_repository.dart';
import 'package:dry_devil/modules/vulnerabilities/repositories/vuln_scan/query/detect_vuln_tools_query.dart';
import 'package:dry_devil/modules/vulnerabilities/repositories/vuln_scan/query/start_vuln_scan_query.dart';
import 'package:dry_devil/modules/vulnerabilities/services/command_builder/i_vuln_command_builder.dart';
import 'package:dry_devil/modules/vulnerabilities/services/vuln_scan/i_vuln_scan_service.dart';
import 'package:dry_devil/modules/vulnerabilities/services/vuln_scan/input_output/detect_tools/detect_tools_input.dart';
import 'package:dry_devil/modules/vulnerabilities/services/vuln_scan/input_output/detect_tools/detect_tools_output.dart';
import 'package:dry_devil/modules/vulnerabilities/services/vuln_scan/input_output/parse_findings/parse_vuln_findings_input.dart';
import 'package:dry_devil/modules/vulnerabilities/services/vuln_scan/input_output/parse_findings/parse_vuln_findings_output.dart';
import 'package:dry_devil/modules/vulnerabilities/services/vuln_scan/input_output/start_scan/start_vuln_scan_input.dart';
import 'package:dry_devil/modules/vulnerabilities/services/vuln_scan/input_output/start_scan/start_vuln_scan_output.dart';
import 'package:dry_devil/modules/vulnerabilities/services/vuln_scan/open_vas_detection_runner.dart';
import 'package:dry_devil/modules/vulnerabilities/services/vuln_scan/vuln_finding_mapper.dart';

/// Implementación de [IVulnScanService].
///
/// Reutiliza el parser XML de Nmap y el mapeador de hallazgos; no reutiliza el
/// repositorio ni el cubit de Nmap para mantener el ciclo de vida separado.
/// OpenVAS se ejecuta contra el bridge remoto a través de
/// [OpenVasDetectionRunner].
final class VulnScanService implements IVulnScanService {
  VulnScanService({
    required IVulnScanRepository repository,
    required IVulnCommandBuilder commandBuilder,
    required INmapReportParser reportParser,
    required IOpenVasEndpointSource endpointSource,
    required IGvmBridgeClient bridgeClient,
    required OpenVasDetectionRunner openVasRunner,
    VulnFindingMapper mapper = const VulnFindingMapper(),
  }) : _repository = repository,
       _commandBuilder = commandBuilder,
       _reportParser = reportParser,
       _endpointSource = endpointSource,
       _bridgeClient = bridgeClient,
       _openVasRunner = openVasRunner,
       _mapper = mapper;

  final IVulnScanRepository _repository;
  final IVulnCommandBuilder _commandBuilder;
  final INmapReportParser _reportParser;
  final IOpenVasEndpointSource _endpointSource;
  final IGvmBridgeClient _bridgeClient;
  final OpenVasDetectionRunner _openVasRunner;
  final VulnFindingMapper _mapper;

  @override
  Future<DetectToolsOutput> detectTools([
    DetectToolsInput input = const DetectToolsInput(),
  ]) async {
    final result = await _repository.detectTools(const DetectVulnToolsQuery());
    final statuses = result.valueOrNull;
    if (statuses == null) {
      return DetectToolsFailed(result.errorOrNull ?? const GenericError());
    }

    final openVas = await _openVasStatus();
    final merged = <VulnToolStatus>[
      for (final status in statuses)
        if (status.id == openVas.id) openVas else status,
    ];
    if (!statuses.any((status) => status.id == openVas.id)) {
      merged.add(openVas);
    }
    return DetectToolsSuccess(List<VulnToolStatus>.unmodifiable(merged));
  }

  @override
  Future<StartVulnScanOutput> start(StartVulnScanInput input) async {
    if (input.tool == VulnDetectionTool.openVas) {
      final endpointResult = await _endpointSource.read();
      final endpoint = endpointResult.valueOrNull;
      if (endpoint == null) {
        return const StartVulnScanFailed(
          InvalidOperation('openvas_not_configured'),
        );
      }

      final started = await _openVasRunner.start(endpoint, input.target);
      return started.fold(
        onSuccess: StartVulnScanSuccess.new,
        onFailure: StartVulnScanFailed.new,
      );
    }

    final built = _commandBuilder.buildDetection(input.tool, input.target);
    final args = built.valueOrNull;
    if (args == null) {
      return StartVulnScanFailed(built.errorOrNull ?? const GenericError());
    }

    final result = await _repository.start(
      StartVulnScanQuery(tool: input.tool, target: input.target),
      args,
    );
    return result.fold(
      onSuccess: StartVulnScanSuccess.new,
      onFailure: StartVulnScanFailed.new,
    );
  }

  @override
  Future<ParseVulnFindingsOutput> findings(ParseVulnFindingsInput input) async {
    final preParsed = input.session.preParsedFindings;
    if (preParsed != null) {
      try {
        return ParseVulnFindingsSuccess(await preParsed);
      } on Object catch (error) {
        return ParseVulnFindingsFailed(UnexpectedError('$error'));
      }
    }

    final reportResult = await _repository.readReport(input.session);
    final xml = reportResult.valueOrNull;
    if (xml == null) {
      return ParseVulnFindingsFailed(
        reportResult.errorOrNull ?? const GenericError(),
      );
    }

    return switch (_reportParser.parse(ParseNmapReportInput(xml))) {
      ParseNmapReportFailed(:final error) => ParseVulnFindingsFailed(error),
      ParseNmapReportSuccess(:final report) => ParseVulnFindingsSuccess(
        _mapper.map(report.hosts),
      ),
    };
  }

  /// Resuelve la disponibilidad de OpenVAS consultando el endpoint guardado y
  /// la salud del bridge. Cualquier fallo degrada a `requiresConfig`.
  Future<VulnToolStatus> _openVasStatus() async {
    final endpoint = (await _endpointSource.read()).valueOrNull;
    if (endpoint == null) {
      return _openVasRequiresConfig(
        'Configurá un servidor OpenVAS en Ajustes.',
      );
    }

    final server = GvmServer(
      host: endpoint.host,
      port: endpoint.port,
      mode: endpoint.mode,
    );
    final health = (await _bridgeClient.health(server)).valueOrNull;
    if (health == null || health.gvmd != 'ok') {
      return _openVasRequiresConfig(
        'No se pudo conectar a ${endpoint.host}:${endpoint.port}',
      );
    }

    return VulnToolStatus(
      id: VulnDetectionTool.openVas.name,
      label: VulnDetectionTool.openVas.label,
      state: VulnToolState.available,
      detail: health.feedsReady
          ? 'Servidor listo'
          : 'Servidor conectado; feeds sincronizando',
      executablePath: endpoint.baseUrl,
    );
  }

  VulnToolStatus _openVasRequiresConfig(String detail) {
    return VulnToolStatus(
      id: VulnDetectionTool.openVas.name,
      label: VulnDetectionTool.openVas.label,
      state: VulnToolState.requiresConfig,
      detail: detail,
    );
  }
}
