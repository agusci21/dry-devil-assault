import 'package:dry_devil/core/logging/app_log_level.dart';
import 'package:dry_devil/core/logging/i_app_logger.dart';
import 'package:dry_devil/integrations/logging/log_redactor.dart';
import 'package:dry_devil/integrations/process/i_detached_process_runner.dart';
import 'package:dry_devil/integrations/process/i_process_runner.dart';

/// Decorates an [IProcessRunner] with audit logging.
///
/// Every native tool executed by the app (nmap, hcxdumptool, apt-get, iw…)
/// leaves a start/finish record with duration, exit code and the stderr tail.
/// That is usually enough to explain a failed scan over SSH without reproducing
/// it on the device.
///
/// When the wrapped runner supports [IDetachedProcessRunner], that capability
/// is forwarded too, with the same audit trail.
final class LoggingProcessRunner
    implements IProcessRunner, IDetachedProcessRunner {
  LoggingProcessRunner({
    required IProcessRunner inner,
    required IAppLogger logger,
    DateTime Function()? clock,
    int maxStderrLines = 40,
  }) : _inner = inner,
       _logger = logger,
       _clock = clock ?? DateTime.now,
       _maxStderrLines = maxStderrLines;

  final IProcessRunner _inner;
  final IAppLogger _logger;
  final DateTime Function() _clock;
  final int _maxStderrLines;

  @override
  Future<CommandResult> run(String executable, List<String> arguments) async {
    final startedAt = _clock();
    _logger.debug(
      'process.start',
      'Ejecutando $executable.',
      data: _commandData(executable, arguments),
    );
    try {
      final result = await _inner.run(executable, arguments);
      final duration = _clock().difference(startedAt);
      _logger.log(
        result.isSuccess ? AppLogLevel.info : AppLogLevel.warning,
        'process.finish',
        result.isSuccess
            ? '$executable terminó correctamente.'
            : '$executable terminó con código ${result.exitCode}.',
        data: <String, Object?>{
          ..._commandData(executable, arguments),
          'exitCode': result.exitCode,
          'durationMs': duration.inMilliseconds,
          if (result.stderrTrimmed.isNotEmpty)
            'stderr': LogRedactor.redactValue(_excerpt(result.stderrTrimmed)),
        },
      );
      return result;
    } catch (error, stackTrace) {
      _logger.error(
        'process.failed',
        'No se pudo ejecutar $executable.',
        data: <String, Object?>{
          ..._commandData(executable, arguments),
          'error': LogRedactor.redactValue('$error'),
          'stack': '$stackTrace',
        },
      );
      rethrow;
    }
  }

  @override
  Future<IProcessHandle> start(String executable, List<String> arguments) {
    return _startWith(executable, arguments, _inner.start);
  }

  /// Starts the command detached when the wrapped runner can do it; otherwise
  /// it falls back to a regular start so callers always get a handle.
  @override
  Future<IProcessHandle> startDetached(
    String executable,
    List<String> arguments,
  ) {
    final inner = _inner;
    final detached = inner is IDetachedProcessRunner
        ? inner as IDetachedProcessRunner
        : null;
    return _startWith(
      executable,
      arguments,
      detached != null ? detached.startDetached : inner.start,
    );
  }

  Future<IProcessHandle> _startWith(
    String executable,
    List<String> arguments,
    Future<IProcessHandle> Function(String, List<String>) launch,
  ) async {
    final startedAt = _clock();
    _logger.info(
      'process.start',
      'Iniciando $executable.',
      data: _commandData(executable, arguments),
    );
    try {
      final handle = await launch(executable, arguments);
      return _LoggingProcessHandle(
        inner: handle,
        logger: _logger,
        clock: _clock,
        startedAt: startedAt,
        executable: executable,
        arguments: arguments,
        maxStderrLines: _maxStderrLines,
      );
    } catch (error, stackTrace) {
      _logger.error(
        'process.failed',
        'No se pudo iniciar $executable.',
        data: <String, Object?>{
          ..._commandData(executable, arguments),
          'error': LogRedactor.redactValue('$error'),
          'stack': '$stackTrace',
        },
      );
      rethrow;
    }
  }

  Map<String, Object?> _commandData(String executable, List<String> arguments) {
    return <String, Object?>{
      'executable': executable,
      'args': LogRedactor.redactArguments(arguments),
    };
  }

  String _excerpt(String value) {
    const maxChars = 4000;
    if (value.length <= maxChars) return value;
    return value.substring(value.length - maxChars);
  }
}

final class _LoggingProcessHandle implements IProcessHandle {
  _LoggingProcessHandle({
    required IProcessHandle inner,
    required IAppLogger logger,
    required DateTime Function() clock,
    required DateTime startedAt,
    required String executable,
    required List<String> arguments,
    required int maxStderrLines,
  }) : _inner = inner,
       _logger = logger,
       _clock = clock,
       _startedAt = startedAt,
       _executable = executable,
       _arguments = arguments,
       _maxStderrLines = maxStderrLines;

  final IProcessHandle _inner;
  final IAppLogger _logger;
  final DateTime Function() _clock;
  final DateTime _startedAt;
  final String _executable;
  final List<String> _arguments;
  final int _maxStderrLines;
  final List<String> _stderrTail = <String>[];

  @override
  int? get pid => _inner.pid;

  Map<String, Object?> get _data => <String, Object?>{
    'executable': _executable,
    'args': LogRedactor.redactArguments(_arguments),
  };

  @override
  Stream<String> get stdoutLines => _inner.stdoutLines;

  @override
  Stream<String> get stderrLines => _inner.stderrLines.map((line) {
    _stderrTail.add(line);
    if (_stderrTail.length > _maxStderrLines) _stderrTail.removeAt(0);
    return line;
  });

  @override
  late final Future<int> exitCode = _inner.exitCode.then((code) {
    final duration = _clock().difference(_startedAt);
    _logger.log(
      code == 0 ? AppLogLevel.info : AppLogLevel.warning,
      'process.finish',
      code == 0
          ? '$_executable terminó correctamente.'
          : '$_executable terminó con código $code.',
      data: <String, Object?>{
        ..._data,
        'exitCode': code,
        'durationMs': duration.inMilliseconds,
        if (_stderrTail.isNotEmpty)
          'stderr': LogRedactor.redactValue(_stderrTail.join('\n')),
      },
    );
    return code;
  });

  @override
  void interrupt() {
    _logger.warning(
      'process.stop',
      'Interrumpiendo $_executable.',
      data: _data,
    );
    _inner.interrupt();
  }

  @override
  void kill() {
    _logger.warning('process.stop', 'Deteniendo $_executable.', data: _data);
    _inner.kill();
  }

  @override
  void forceKill() {
    _logger.warning(
      'process.stop',
      'Forzando el cierre de $_executable.',
      data: _data,
    );
    _inner.forceKill();
  }

  @override
  void pause() => _inner.pause();

  @override
  void resume() => _inner.resume();
}
