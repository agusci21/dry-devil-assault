import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/logging/i_app_logger.dart';
import 'package:dry_devil/core/logging/noop_app_logger.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/integrations/process/i_process_runner.dart';
import 'package:dry_devil/modules/software/entities/software_tool.dart';
import 'package:dry_devil/modules/software/repositories/software/i_software_repository.dart';

/// Probes native tools and installs missing packages with apt-get.
final class SoftwareRepository implements ISoftwareRepository {
  SoftwareRepository({
    required IProcessRunner processRunner,
    IAppLogger? logger,
  }) : _processRunner = processRunner,
       _logger = logger ?? const NoopAppLogger();

  final IProcessRunner _processRunner;
  final IAppLogger _logger;

  @override
  Future<Result<SoftwareReport>> check() async {
    final tools = await Future.wait([
      for (final id in SoftwareToolId.values) _probe(id),
    ]);
    return Success(SoftwareReport(tools));
  }

  @override
  Future<Result<SoftwareReport>> install(InstallSoftwareQuery query) async {
    final packages = query.packages.toSet().toList()..sort();
    if (packages.isEmpty) return check();
    try {
      final root = await _isRoot();
      if (root.isFailure) return Failure(root.errorOrNull!);
      final prefix = root.valueOrNull! ? null : const ['sudo', '-n'];
      // A stale package list is common on kiosks; update best-effort and still
      // try the install with whatever lists are cached.
      await _runApt(prefix, const ['update', '-qq']);
      _logger.info(
        'software.install_started',
        'Instalando paquetes del sistema.',
        data: <String, Object?>{'packages': packages},
      );
      final install = await _runApt(prefix, [
        'install',
        '-y',
        '--no-install-recommends',
        ...packages,
      ]);
      if (!install.isSuccess) {
        return _failure(
          'software.install_failed',
          CouldNotExecute(
            'software_install_failed',
            details: _details(install),
          ),
        );
      }
      _logger.info(
        'software.install_finished',
        'Paquetes instalados correctamente.',
        data: <String, Object?>{'packages': packages},
      );
      return await check();
    } catch (error) {
      return _failure(
        'software.install_failed',
        CouldNotExecute('software_install_failed', details: '$error'),
      );
    }
  }

  Future<SoftwareTool> _probe(SoftwareToolId id) async {
    try {
      final result = await _processRunner.run(
        id.executable,
        id.versionArguments,
      );
      final output = result.stdoutTrimmed.isNotEmpty
          ? result.stdoutTrimmed
          : result.stderrTrimmed;
      final installed = result.isSuccess || output.isNotEmpty;
      final version = installed && output.isNotEmpty
          ? output.split('\n').first.trim()
          : null;
      _logger.debug(
        'software.probe',
        installed
            ? '${id.executable} disponible.'
            : '${id.executable} no está instalado.',
        data: <String, Object?>{
          'tool': id.name,
          'installed': installed,
          'version': ?version,
        },
      );
      return SoftwareTool(
        id: id,
        installed: installed,
        version: version,
      );
    } catch (error) {
      _logger.warning(
        'software.probe_failed',
        'No se pudo comprobar ${id.executable}.',
        data: <String, Object?>{'tool': id.name, 'error': '$error'},
      );
      return SoftwareTool.missing(id);
    }
  }

  Future<Result<bool>> _isRoot() async {
    try {
      final result = await _processRunner.run('id', const ['-u']);
      if (!result.isSuccess) {
        return _failure(
          'software.privilege_check_failed',
          CouldNotExecute(
            'software_privilege_check_failed',
            details: _details(result),
          ),
        );
      }
      return Success(result.stdoutTrimmed == '0');
    } catch (error) {
      return _failure(
        'software.privilege_check_failed',
        CouldNotExecute(
          'software_privilege_check_failed',
          details: '$error',
        ),
      );
    }
  }

  Future<CommandResult> _runApt(List<String>? prefix, List<String> args) {
    if (prefix == null) return _processRunner.run('apt-get', args);
    return _processRunner.run(prefix.first, [
      ...prefix.skip(1),
      'apt-get',
      ...args,
    ]);
  }

  String _details(CommandResult result) {
    final raw = result.stderrTrimmed.isNotEmpty
        ? result.stderrTrimmed
        : result.stdoutTrimmed;
    if (raw.length <= 400) return raw;
    return raw.substring(raw.length - 400);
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
