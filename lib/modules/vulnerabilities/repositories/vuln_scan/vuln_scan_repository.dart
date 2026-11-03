import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/logging/i_app_logger.dart';
import 'package:dry_devil/core/logging/noop_app_logger.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/integrations/nmap_output/i_nmap_xml_output.dart';
import 'package:dry_devil/integrations/nmap_output/nmap_xml_output.dart';
import 'package:dry_devil/integrations/process/i_process_runner.dart';
import 'package:dry_devil/integrations/vuln_tools/i_vuln_tool_probe.dart';
import 'package:dry_devil/integrations/vuln_tools/vuln_tool_probe.dart';
import 'package:dry_devil/modules/vulnerabilities/entities/vuln_run_session.dart';
import 'package:dry_devil/modules/vulnerabilities/entities/vuln_tool.dart';
import 'package:dry_devil/modules/vulnerabilities/repositories/vuln_scan/i_vuln_scan_repository.dart';
import 'package:dry_devil/modules/vulnerabilities/repositories/vuln_scan/query/detect_vuln_tools_query.dart';
import 'package:dry_devil/modules/vulnerabilities/repositories/vuln_scan/query/start_vuln_scan_query.dart';

/// Implementación de [IVulnScanRepository] sobre [IProcessRunner] y
/// [INmapXmlOutputFactory].
///
/// La detección reutiliza el binario de nmap con el script elegido. El XML
/// temporal se escribe fuera de Hive y se elimina al leerlo (o al fallar el
/// arranque), para no acumular reportes en la Pi.
final class VulnScanRepository implements IVulnScanRepository {
  VulnScanRepository({
    required IProcessRunner processRunner,
    INmapXmlOutputFactory? xmlOutputFactory,
    IVulnToolProbe? toolProbe,
    IAppLogger? logger,
  }) : _processRunner = processRunner,
       _xmlOutputFactory = xmlOutputFactory ?? const NmapXmlOutputFactory(),
       _toolProbe = toolProbe ?? VulnToolProbe(processRunner: processRunner),
       _logger = logger ?? const NoopAppLogger();

  static const String _nmapExecutable = 'nmap';

  final IProcessRunner _processRunner;
  final INmapXmlOutputFactory _xmlOutputFactory;
  final IVulnToolProbe _toolProbe;
  final IAppLogger _logger;

  @override
  Future<Result<List<VulnToolStatus>>> detectTools(
    DetectVulnToolsQuery query,
  ) async {
    try {
      return Success(await _toolProbe.probeAllDetection());
    } catch (error) {
      return _failure(
        'vulnerabilities.tool_probe_failed',
        CouldNotExecute('vuln_tool_probe_failed', details: '$error'),
      );
    }
  }

  @override
  Future<Result<VulnRunSession>> start(
    StartVulnScanQuery query,
    List<String> args,
  ) async {
    if (query.tool == VulnDetectionTool.openVas) {
      return const Failure<VulnRunSession>(
        InvalidOperation('openvas_not_configured'),
      );
    }

    INmapXmlOutput? output;
    try {
      output = await _xmlOutputFactory.create();
      final handle = await _processRunner.start(_nmapExecutable, <String>[
        ...args,
        '-oX',
        output.path,
      ]);
      _logger.info(
        'vulnerabilities.scan_started',
        'Detección de vulnerabilidades iniciada.',
        data: <String, Object?>{
          'tool': query.tool.name,
          'target': query.target.toNmapText(),
        },
      );
      final xmlOutput = output;
      final reportXml = handle.exitCode
          .then<String?>((_) => xmlOutput.readAndDelete())
          .catchError((Object _) => null);
      return Success(
        VulnRunSession(
          stdoutLines: handle.stdoutLines,
          stderrLines: handle.stderrLines,
          exitCode: handle.exitCode,
          stop: handle.kill,
          reportXml: reportXml,
        ),
      );
    } catch (error) {
      await output?.readAndDelete();
      return _failure(
        'vulnerabilities.scan_start_failed',
        CouldNotExecute('vuln_scan_start_failed', details: '$error'),
      );
    }
  }

  @override
  Future<Result<String>> readReport(VulnRunSession session) async {
    try {
      final xml = await session.reportXml;
      if (xml == null || xml.trim().isEmpty) {
        return _failure(
          'vulnerabilities.report_missing',
          const CouldNotExecute(
            'vuln_report_missing',
            details: 'El escaneo no generó un reporte XML legible.',
          ),
        );
      }
      return Success(xml);
    } catch (error) {
      return _failure(
        'vulnerabilities.report_read_failed',
        CouldNotExecute('vuln_report_read_failed', details: '$error'),
      );
    }
  }

  Failure<T> _failure<T>(String event, AppError error) {
    _logger.error(
      event,
      error.message,
      data: <String, Object?>{'code': error.code},
    );
    return Failure<T>(error);
  }
}
