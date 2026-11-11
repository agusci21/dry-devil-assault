import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/logging/i_app_logger.dart';
import 'package:dry_devil/core/logging/noop_app_logger.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/integrations/nmap_output/i_nmap_xml_output.dart';
import 'package:dry_devil/integrations/nmap_output/nmap_xml_output.dart';
import 'package:dry_devil/integrations/process/i_process_runner.dart';
import 'package:dry_devil/modules/nmap/entities/nmap_session.dart';
import 'package:dry_devil/modules/nmap/repositories/nmap/i_nmap_repository.dart';
import 'package:dry_devil/modules/nmap/repositories/nmap/query/privilege_query.dart';
import 'package:dry_devil/modules/nmap/repositories/nmap/query/start_nmap_query.dart';

/// `INmapRepository` implementation over [IProcessRunner].
final class NmapRepository implements INmapRepository {
  NmapRepository({
    required IProcessRunner processRunner,
    INmapXmlOutputFactory? xmlOutputFactory,
    IAppLogger? logger,
  }) : _processRunner = processRunner,
       _xmlOutputFactory = xmlOutputFactory ?? const NmapXmlOutputFactory(),
       _logger = logger ?? const NoopAppLogger();

  final IProcessRunner _processRunner;
  final INmapXmlOutputFactory _xmlOutputFactory;
  final IAppLogger _logger;

  @override
  Future<Result<bool>> isRoot(PrivilegeQuery query) async {
    try {
      final result = await _processRunner.run('id', const ['-u']);
      if (!result.isSuccess) {
        return _failure(
          'nmap.privilege_check_failed',
          CouldNotExecute(
            'nmap_privilege_check_failed',
            details: result.stderrTrimmed.isEmpty
                ? 'No se pudo comprobar el usuario.'
                : result.stderrTrimmed,
          ),
        );
      }
      return Success(result.stdoutTrimmed == '0');
    } catch (error) {
      return _failure(
        'nmap.privilege_check_failed',
        CouldNotExecute('nmap_privilege_check_failed', details: '$error'),
      );
    }
  }

  @override
  Future<Result<NmapSession>> start(StartNmapQuery query) async {
    INmapXmlOutput? output;
    try {
      output = await _xmlOutputFactory.create();
      final handle = await _processRunner.start(query.command.executable, [
        ...query.command.arguments,
        '-oX',
        output.path,
      ]);
      _logger.info(
        'nmap.scan_started',
        'Escaneo nmap iniciado.',
        data: <String, Object?>{
          'targets': query.command.targets,
          'executable': query.command.executable,
        },
      );
      final xmlOutput = output;
      final exitCode = handle.exitCode;
      final reportXml = exitCode
          .then<String?>((_) => xmlOutput.readAndDelete())
          .catchError((Object _) => null);
      return Success(
        NmapSession(
          stdoutLines: handle.stdoutLines,
          stderrLines: handle.stderrLines,
          exitCode: exitCode,
          stop: handle.kill,
          interrupt: handle.interrupt,
          reportXml: reportXml,
        ),
      );
    } catch (error) {
      await output?.readAndDelete();
      return _failure(
        'nmap.start_failed',
        CouldNotExecute('nmap_start_failed', details: '$error'),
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
