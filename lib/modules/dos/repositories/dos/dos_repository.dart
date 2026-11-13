import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/logging/i_app_logger.dart';
import 'package:dry_devil/core/logging/noop_app_logger.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/integrations/dos_tools/i_dos_tool_probe.dart';
import 'package:dry_devil/integrations/process/i_detached_process_runner.dart';
import 'package:dry_devil/integrations/process/i_process_runner.dart';
import 'package:dry_devil/modules/dos/entities/dos_capabilities.dart';
import 'package:dry_devil/modules/dos/entities/dos_process_handle.dart';
import 'package:dry_devil/modules/dos/repositories/dos/i_dos_repository.dart';
import 'package:dry_devil/modules/dos/repositories/dos/query/dos_start_command.dart';
import 'package:dry_devil/modules/dos/repositories/dos/query/probe_dos_capabilities_query.dart';

/// Repository that maps the DoS integration boundaries to domain entities.
///
/// It delegates capability detection to [IDosToolProbe] and process launching
/// to [IProcessRunner]; it never spawns `Process` directly nor uses a shell.
final class DosRepository implements IDosRepository {
  DosRepository({
    required IDosToolProbe probe,
    required IProcessRunner processRunner,
    IAppLogger? logger,
  }) : _probe = probe,
       _processRunner = processRunner,
       _logger = logger ?? const NoopAppLogger();

  final IDosToolProbe _probe;
  final IProcessRunner _processRunner;
  final IAppLogger _logger;

  @override
  Future<Result<DosCapabilities>> probeCapabilities(
    ProbeDosCapabilitiesQuery query,
  ) {
    return _probe.probe();
  }

  @override
  Future<Result<DosProcessHandle>> start(DosStartCommand command) async {
    try {
      _logger.info(
        'dos.process_start',
        'Iniciando proceso DoS.',
        data: <String, Object?>{
          'executable': command.executable,
          'argumentCount': command.arguments.length,
        },
      );
      final runner = _processRunner;
      // Detach when possible: siege/slowhttptest spawn workers, and stopping
      // only the parent would leave them orphaned. Runners without the optional
      // capability keep the previous behaviour.
      final detached = runner is IDetachedProcessRunner
          ? runner as IDetachedProcessRunner
          : null;
      final launch = detached != null ? detached.startDetached : runner.start;
      final handle = await launch(command.executable, command.arguments);
      return Success(
        DosProcessHandle(
          stdoutLines: handle.stdoutLines,
          stderrLines: handle.stderrLines,
          exitCode: handle.exitCode,
          interrupt: handle.interrupt,
          kill: handle.kill,
          forceKill: handle.forceKill,
          pid: handle.pid,
        ),
      );
    } catch (error) {
      _logger.error(
        'dos.process_start_failed',
        'No se pudo iniciar el proceso DoS.',
        data: <String, Object?>{
          'executable': command.executable,
          'argumentCount': command.arguments.length,
          'errorType': error.runtimeType.toString(),
        },
      );
      return Failure(CouldNotExecute('dos_start_failed', details: '$error'));
    }
  }
}
