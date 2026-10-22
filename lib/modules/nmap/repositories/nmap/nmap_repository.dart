import 'package:dry_devil/core/errors/app_error.dart';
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
  }) : _processRunner = processRunner,
       _xmlOutputFactory = xmlOutputFactory ?? const NmapXmlOutputFactory();

  final IProcessRunner _processRunner;
  final INmapXmlOutputFactory _xmlOutputFactory;

  @override
  Future<Result<bool>> isRoot(PrivilegeQuery query) async {
    try {
      final result = await _processRunner.run('id', const ['-u']);
      if (!result.isSuccess) {
        return Failure(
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
      return Failure(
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
      final xmlOutput = output;
      final reportXml = handle.exitCode
          .then<String?>((_) => xmlOutput.readAndDelete())
          .catchError((Object _) => null);
      return Success(
        NmapSession(
          stdoutLines: handle.stdoutLines,
          stderrLines: handle.stderrLines,
          exitCode: handle.exitCode,
          stop: handle.kill,
          reportXml: reportXml,
        ),
      );
    } catch (error) {
      await output?.readAndDelete();
      return Failure(CouldNotExecute('nmap_start_failed', details: '$error'));
    }
  }
}
