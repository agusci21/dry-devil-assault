import 'dart:async';
import 'dart:collection';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/logging/i_app_logger.dart';
import 'package:dry_devil/core/logging/noop_app_logger.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/dos/entities/dos_process_handle.dart';
import 'package:dry_devil/modules/dos/entities/dos_run_config.dart';
import 'package:dry_devil/modules/dos/entities/dos_session.dart';
import 'package:dry_devil/modules/dos/repositories/dos/i_dos_repository.dart';
import 'package:dry_devil/modules/dos/repositories/dos/query/dos_start_command.dart';

/// Invoked once a session reaches a terminal state, before the final
/// [DosSessionFinished] event is emitted.
typedef DosRunFinishedCallback = Future<void> Function(
  DosSession session,
  DosSessionFinished event,
);

/// Result of an explicit [DosProcessSupervisor.stop].
final class DosStopResult {
  const DosStopResult({required this.outcome, this.exitCode, this.errorCode});

  final DosOutcome outcome;
  final int? exitCode;
  final String? errorCode;
}

/// Owns a single DoS process at a time: starts it through
/// [IDosRepository], streams throttled log lines, enforces the optional run
/// limit and guarantees exactly one terminal event per session.
///
/// It never uses a shell: [start] receives the argv list already validated by
/// the command builders.
final class DosProcessSupervisor {
  DosProcessSupervisor({required IDosRepository repository, IAppLogger? logger})
    : _repository = repository,
      _logger = logger ?? const NoopAppLogger();

  static const int _maxLogLinesPerSecond = 20;
  static const Duration _logInterval = Duration(
    milliseconds: 1000 ~/ _maxLogLinesPerSecond,
  );
  static const int _maxQueuedLines = 200;
  static const Duration _interruptGrace = Duration(seconds: 3);
  static const Duration _killGrace = Duration(seconds: 1);

  final IDosRepository _repository;
  final IAppLogger _logger;

  final StreamController<DosSessionEvent> _events =
      StreamController<DosSessionEvent>.broadcast();
  final Queue<String> _stdoutQueue = Queue<String>();
  final Queue<String> _stderrQueue = Queue<String>();

  DosSession? _activeSession;
  DosProcessHandle? _handle;
  StreamSubscription<String>? _stdoutSubscription;
  StreamSubscription<String>? _stderrSubscription;
  Timer? _logTimer;
  Timer? _limitTimer;
  DosRunFinishedCallback? _onFinished;

  Future<void>? _finalizeFuture;
  Future<int?>? _termination;
  DosOutcome? _requestedOutcome;
  bool _starting = false;
  bool _preferStdout = true;
  bool _finalized = true;
  bool _disposed = false;
  Completer<void>? _startDone;
  Future<void>? _disposeFuture;

  /// Live events: started, throttled log lines and the final finished event.
  Stream<DosSessionEvent> get events => _events.stream;

  /// Currently running session, if any.
  DosSession? get activeSession => _activeSession;

  /// Starts [argv] as a DoS session.
  ///
  /// [argv] must be non-empty and is executed without a shell. Only one
  /// session may be active at a time.
  Future<Result<DosSession>> start({
    required String sessionId,
    required DosRunConfig config,
    required List<String> argv,
    Duration? limit,
    DosRunFinishedCallback? onFinished,
  }) async {
    if (_disposed) {
      return const Failure<DosSession>(CouldNotExecute('dos_shutdown'));
    }
    if (_starting || _activeSession != null) {
      return const Failure<DosSession>(
        CouldNotExecute('dos_session_already_running'),
      );
    }
    if (argv.isEmpty) {
      return const Failure<DosSession>(InvalidOperation('dos_invalid_command'));
    }

    _starting = true;
    final startDone = Completer<void>();
    _startDone = startDone;
    try {
      final result = await _repository.start(
        DosStartCommand(
          executable: argv.first,
          arguments: argv.skip(1).toList(),
        ),
      );

      if (_disposed) {
        if (result case Success<DosProcessHandle>(:final value)) {
          value.forceKill();
          _logger.warning(
            'dos.supervisor_kill',
            'El supervisor se cerró durante el arranque; proceso descartado.',
            data: <String, Object?>{'sessionId': sessionId},
          );
        }
        return const Failure<DosSession>(CouldNotExecute('dos_shutdown'));
      }

      final DosProcessHandle handle;
      switch (result) {
        case Success<DosProcessHandle>(:final value):
          handle = value;
        case Failure<DosProcessHandle>(:final error):
          _logger.error(
            'dos.supervisor_start_failed',
            'No se pudo iniciar el proceso DoS.',
            data: <String, Object?>{
              'sessionId': sessionId,
              'errorCode': error.code,
            },
          );
          return Failure<DosSession>(error);
      }

      final startedAt = DateTime.now();
      final session = DosSession(
        id: sessionId,
        techniqueId: config.techniqueId,
        config: config,
        startedAt: startedAt,
        pid: handle.pid,
      );

      _activeSession = session;
      _handle = handle;
      _onFinished = onFinished;
      _requestedOutcome = null;
      _termination = null;
      _finalizeFuture = null;
      _finalized = false;
      _stdoutQueue.clear();
      _stderrQueue.clear();
      _preferStdout = true;

      _stdoutSubscription = handle.stdoutLines.listen(
        (line) => _enqueue(_stdoutQueue, line),
        onError: (Object error) => _logStreamError(session, 'stdout', error),
      );
      _stderrSubscription = handle.stderrLines.listen(
        (line) => _enqueue(_stderrQueue, line),
        onError: (Object error) => _logStreamError(session, 'stderr', error),
      );
      _logTimer = Timer.periodic(_logInterval, (_) => _drainQueues());

      if (limit != null && limit > Duration.zero) {
        _limitTimer = Timer(limit, () {
          _limitTimer = null;
          unawaited(_finishAtLimit(session));
        });
      }

      unawaited(_watchExit(session, handle));

      _logger.info(
        'dos.supervisor_started',
        'Sesión DoS iniciada.',
        data: <String, Object?>{
          'sessionId': session.id,
          'techniqueId': session.techniqueId,
        },
      );
      _emit(
        DosSessionStarted(
          sessionId: session.id,
          startedAt: startedAt,
          pid: handle.pid,
        ),
      );
      return Success<DosSession>(session);
    } finally {
      _starting = false;
      _startDone = null;
      if (!startDone.isCompleted) startDone.complete();
    }
  }

  /// Requests a graceful stop (SIGINT) and forces SIGKILL if the process does
  /// not exit within [_interruptGrace]. The total grace (4 s) stays below the
  /// 15 s shutdown timeout of `AppShutdownCoordinator`, which also covers the
  /// monitor-mode restore (`systemctl start NetworkManager`).
  Future<Result<DosStopResult>> stop({String? sessionId}) async {
    final session = _activeSession;
    if (session == null || (sessionId != null && sessionId != session.id)) {
      return const Failure<DosStopResult>(
        InvalidOperation('dos_no_active_session'),
      );
    }

    final exitCode = await _requestTermination(DosOutcome.cancelled);
    await _finalize(session, DosOutcome.cancelled, exitCode: exitCode);
    return Success<DosStopResult>(
      DosStopResult(outcome: DosOutcome.cancelled, exitCode: exitCode),
    );
  }

  /// Stops any active session and closes the event stream.
  ///
  /// Idempotent: repeated calls return the same future and never close the
  /// stream twice. If a [start] is still in flight, it waits for that start to
  /// finish so the process is not left orphaned (the start sees [_disposed] and
  /// force-kills the handle it just obtained).
  Future<void> dispose() {
    final existing = _disposeFuture;
    if (existing != null) return existing;

    final future = _dispose();
    _disposeFuture = future;
    return future;
  }

  Future<void> _dispose() async {
    _disposed = true;

    final startDone = _startDone;
    if (startDone != null) {
      await startDone.future;
    }

    final session = _activeSession;
    if (session != null) {
      final exitCode = await _requestTermination(DosOutcome.interrupted);
      await _finalize(session, DosOutcome.interrupted, exitCode: exitCode);
    } else {
      final pending = _finalizeFuture;
      if (pending != null) await pending;
    }

    _limitTimer?.cancel();
    _limitTimer = null;
    _logTimer?.cancel();
    _logTimer = null;

    final stdoutSubscription = _stdoutSubscription;
    final stderrSubscription = _stderrSubscription;
    _stdoutSubscription = null;
    _stderrSubscription = null;
    await stdoutSubscription?.cancel();
    await stderrSubscription?.cancel();
    _stdoutQueue.clear();
    _stderrQueue.clear();

    if (!_events.isClosed) {
      await _events.close();
    }
  }

  void _enqueue(Queue<String> queue, String line) {
    if (_finalized) return;
    if (queue.length >= _maxQueuedLines) {
      queue.removeFirst();
    }
    queue.addLast(line);
  }

  /// Emits at most one line per tick (20 lines/s across both streams).
  void _drainQueues() {
    if (_finalized) return;

    final preferStdout = _preferStdout;
    _preferStdout = !preferStdout;

    String? line;
    var isError = false;
    if (preferStdout) {
      if (_stdoutQueue.isNotEmpty) {
        line = _stdoutQueue.removeFirst();
      } else if (_stderrQueue.isNotEmpty) {
        line = _stderrQueue.removeFirst();
        isError = true;
      }
    } else {
      if (_stderrQueue.isNotEmpty) {
        line = _stderrQueue.removeFirst();
        isError = true;
      } else if (_stdoutQueue.isNotEmpty) {
        line = _stdoutQueue.removeFirst();
      }
    }

    if (line == null) return;
    _emit(
      DosSessionLog(
        text: line,
        isError: isError,
        sessionId: _activeSession?.id,
      ),
    );
  }

  void _logStreamError(DosSession session, String stream, Object error) {
    _logger.warning(
      'dos.supervisor_stream_error',
      'Error leyendo la salida del proceso DoS.',
      data: <String, Object?>{
        'sessionId': session.id,
        'stream': stream,
        'error': '$error',
      },
    );
  }

  Future<void> _watchExit(DosSession session, DosProcessHandle handle) async {
    final int? exitCode;
    try {
      exitCode = await handle.exitCode;
    } on Object catch (error) {
      _logger.error(
        'dos.supervisor_exit_failed',
        'No se pudo leer el código de salida del proceso DoS.',
        data: <String, Object?>{'sessionId': session.id, 'error': '$error'},
      );
      if (_finalized ||
          _activeSession?.id != session.id ||
          _requestedOutcome != null) {
        return;
      }
      await _finalize(
        session,
        DosOutcome.failed,
        errorCode: 'dos_process_failed',
      );
      return;
    }

    if (_finalized ||
        _activeSession?.id != session.id ||
        _requestedOutcome != null) {
      return;
    }

    if (exitCode == 0) {
      await _finalize(session, DosOutcome.completed, exitCode: exitCode);
    } else {
      await _finalize(
        session,
        DosOutcome.failed,
        exitCode: exitCode,
        errorCode: 'dos_process_failed',
      );
    }
  }

  Future<void> _finishAtLimit(DosSession session) async {
    if (_finalized ||
        _activeSession?.id != session.id ||
        _requestedOutcome != null) {
      return;
    }
    final exitCode = await _requestTermination(DosOutcome.completed);
    await _finalize(session, DosOutcome.completed, exitCode: exitCode);
  }

  Future<int?> _requestTermination(DosOutcome outcome) {
    final existing = _termination;
    if (existing != null) return existing;

    _requestedOutcome = outcome;
    final future = _terminateProcess();
    _termination = future;
    return future;
  }

  Future<int?> _terminateProcess() async {
    final handle = _handle;
    if (handle == null) return null;

    final sessionId = _activeSession?.id;
    _logger.info(
      'dos.supervisor_stopping',
      'Deteniendo la sesión DoS.',
      data: <String, Object?>{'sessionId': sessionId},
    );

    handle.interrupt();
    var exitCode = await _waitExit(handle, _interruptGrace);
    if (exitCode == null) {
      _logger.warning(
        'dos.supervisor_kill',
        'El proceso no terminó a tiempo; forzando SIGKILL.',
        data: <String, Object?>{'sessionId': sessionId},
      );
      handle.forceKill();
      exitCode = await _waitExit(handle, _killGrace);
    }
    return exitCode;
  }

  Future<int?> _waitExit(DosProcessHandle handle, Duration timeout) async {
    try {
      return await handle.exitCode.timeout(timeout);
    } on TimeoutException {
      return null;
    } on Object catch (error) {
      _logger.error(
        'dos.supervisor_exit_failed',
        'No se pudo esperar el código de salida del proceso DoS.',
        data: <String, Object?>{'error': '$error'},
      );
      return null;
    }
  }

  Future<void> _finalize(
    DosSession session,
    DosOutcome outcome, {
    int? exitCode,
    String? errorCode,
  }) {
    final existing = _finalizeFuture;
    if (existing != null) return existing;
    if (_finalized) return Future<void>.value();

    _finalized = true;
    final future = _performFinalize(
      session,
      outcome,
      exitCode: exitCode,
      errorCode: errorCode,
    );
    _finalizeFuture = future;
    return future;
  }

  Future<void> _performFinalize(
    DosSession session,
    DosOutcome outcome, {
    int? exitCode,
    String? errorCode,
  }) async {
    _limitTimer?.cancel();
    _limitTimer = null;
    _logTimer?.cancel();
    _logTimer = null;

    final stdoutSubscription = _stdoutSubscription;
    final stderrSubscription = _stderrSubscription;
    _stdoutSubscription = null;
    _stderrSubscription = null;
    _stdoutQueue.clear();
    _stderrQueue.clear();

    _activeSession = null;
    _handle = null;
    _requestedOutcome = null;
    _termination = null;
    final callback = _onFinished;
    _onFinished = null;

    await stdoutSubscription?.cancel();
    await stderrSubscription?.cancel();

    final event = DosSessionFinished(
      outcome: outcome,
      finishedAt: DateTime.now(),
      exitCode: exitCode,
      errorCode: errorCode,
      sessionId: session.id,
    );

    if (callback != null) {
      try {
        await callback(session, event);
      } on Object catch (error) {
        _logger.error(
          'dos.supervisor_callback_failed',
          'Falló el callback de finalización de la sesión DoS.',
          data: <String, Object?>{'sessionId': session.id, 'error': '$error'},
        );
      }
    }

    _logger.info(
      'dos.supervisor_finished',
      'Sesión DoS finalizada.',
      data: <String, Object?>{
        'sessionId': session.id,
        'techniqueId': session.techniqueId,
        'outcome': outcome.name,
        'exitCode': exitCode,
        'errorCode': errorCode,
      },
    );
    _emit(event);
  }

  void _emit(DosSessionEvent event) {
    if (_events.isClosed) return;
    _events.add(event);
  }
}
