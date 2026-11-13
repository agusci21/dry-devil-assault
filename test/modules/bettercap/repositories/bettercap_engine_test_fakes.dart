import 'dart:async';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/integrations/app_shutdown/i_app_shutdown_coordinator.dart';
import 'package:dry_devil/integrations/bettercap/i_bettercap_api_client.dart';
import 'package:dry_devil/integrations/bettercap/i_bettercap_caplet_store.dart';
import 'package:dry_devil/integrations/bettercap/i_bettercap_event_channel.dart';
import 'package:dry_devil/integrations/bettercap/i_bettercap_event_exporter.dart';
import 'package:dry_devil/integrations/bettercap/i_network_interfaces_source.dart';
import 'package:dry_devil/integrations/bettercap/i_port_allocator.dart';
import 'package:dry_devil/integrations/process/i_process_runner.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_interface.dart';
import 'package:dry_devil/modules/bettercap/entities/bettercap_run.dart';
import 'package:dry_devil/modules/bettercap/repositories/bettercap_engine/bettercap_engine_support.dart';
import 'package:dry_devil/modules/bettercap/repositories/bettercap_engine/i_bettercap_run_recorder.dart';

/// Proceso falso con streams broadcast y salida controlada.
final class FakeProcessHandle implements IProcessHandle {
  FakeProcessHandle({
    this.autoExitOnInterrupt = true,
    this.autoExitOnKill = true,
  });

  final bool autoExitOnInterrupt;
  final bool autoExitOnKill;
  final StreamController<String> _stdout = StreamController<String>.broadcast();
  final StreamController<String> _stderr = StreamController<String>.broadcast();
  final Completer<int> _exit = Completer<int>();

  int interruptCalls = 0;
  int killCalls = 0;
  bool get finished => _exit.isCompleted;

  void emitStdout(String line) => _stdout.add(line);

  void emitStderr(String line) => _stderr.add(line);

  void finish(int code) {
    if (!_exit.isCompleted) _exit.complete(code);
  }

  @override
  Stream<String> get stdoutLines => _stdout.stream;

  @override
  Stream<String> get stderrLines => _stderr.stream;

  @override
  Future<int> get exitCode => _exit.future;

  @override
  int? get pid => null;

  @override
  void interrupt() {
    interruptCalls++;
    if (autoExitOnInterrupt) finish(0);
  }

  @override
  void kill() {
    killCalls++;
    if (autoExitOnKill) finish(-9);
  }

  @override
  void forceKill() {}

  @override
  void pause() {}

  @override
  void resume() {}
}

/// Runner de procesos falso con resultados por comando exacto.
final class FakeProcessRunner implements IProcessRunner {
  final Map<String, CommandResult> results = <String, CommandResult>{};
  final List<String> runExecutables = <String>[];
  final List<List<String>> runArguments = <List<String>>[];

  FakeProcessHandle? startHandle;
  Object? startError;
  Object? runError;

  /// Permite responder por llamada; devolver `null` delega en [results].
  FutureOr<CommandResult>? Function(String executable, List<String> arguments)?
  runHandler;

  String? lastStartExecutable;
  List<String>? lastStartArguments;
  int startCalls = 0;

  void setResult(
    String executable,
    List<String> arguments,
    CommandResult result,
  ) {
    results['$executable ${arguments.join(' ')}'] = result;
  }

  @override
  Future<CommandResult> run(String executable, List<String> arguments) async {
    runExecutables.add(executable);
    runArguments.add(arguments);
    final error = runError;
    if (error != null) throw error;
    final handler = runHandler;
    if (handler != null) {
      final handled = handler(executable, arguments);
      if (handled != null) return await handled;
    }
    final custom = results['$executable ${arguments.join(' ')}'];
    if (custom != null) return custom;
    return const CommandResult(exitCode: 0, stdout: '', stderr: '');
  }

  @override
  Future<IProcessHandle> start(
    String executable,
    List<String> arguments,
  ) async {
    startCalls++;
    lastStartExecutable = executable;
    lastStartArguments = arguments;
    final error = startError;
    if (error != null) throw error;
    return startHandle ?? FakeProcessHandle();
  }
}

/// Cliente API falso con respuestas por ruta y comandos registrados.
final class FakeApiClient implements IBettercapApiClient {
  final Map<String, BettercapApiResult> getResults =
      <String, BettercapApiResult>{};
  final List<String> getPaths = <String>[];
  final List<String> commands = <String>[];
  final Set<String> failCommands = <String>{};

  /// Permite responder por ruta; devolver `null` delega en [getResults].
  FutureOr<BettercapApiResult>? Function(String path)? getHandler;

  /// Permite responder por comando de forma síncrona o asíncrona.
  FutureOr<BettercapApiResult> Function(String command)? postHandler;

  bool closed = false;

  @override
  Future<BettercapApiResult> get(String path) async {
    getPaths.add(path);
    final handler = getHandler;
    if (handler != null) {
      final handled = handler(path);
      if (handled != null) return await handled;
    }
    return getResults[path] ?? const BettercapApiOk(null);
  }

  @override
  Future<BettercapApiResult> postCommand(String command) async {
    commands.add(command);
    final handler = postHandler;
    if (handler != null) return await handler(command);
    if (failCommands.contains(command)) {
      return const BettercapApiError(
        BettercapApiErrorKind.badRequest,
        status: 400,
        message: 'command failed',
      );
    }
    return const BettercapApiOk(<String, Object?>{'success': true});
  }

  @override
  Future<void> close() async {
    closed = true;
  }
}

/// Factory que siempre entrega el mismo cliente falso.
final class FakeApiClientFactory implements IBettercapApiClientFactory {
  FakeApiClientFactory(this.client);

  final FakeApiClient client;
  int createCalls = 0;
  int? lastPort;
  String? lastUsername;
  String? lastPassword;

  /// Si no es `null`, [create] lanza este error.
  Object? createError;

  @override
  IBettercapApiClient create({
    required int port,
    required String username,
    required String password,
  }) {
    createCalls++;
    lastPort = port;
    lastUsername = username;
    lastPassword = password;
    final error = createError;
    if (error != null) throw error;
    return client;
  }
}

/// Canal de eventos falso con conexión inmediata.
final class FakeEventChannel implements IBettercapEventChannel {
  final StreamController<String> _frames = StreamController<String>.broadcast();

  bool closed = false;
  int connectCalls = 0;
  Uri? lastUri;
  Map<String, String> lastHeaders = const {};

  /// Si no es `null`, [connect] lanza este error.
  Object? connectError;

  @override
  Stream<String> get frames => _frames.stream;

  void emit(String frame) {
    if (!_frames.isClosed) _frames.add(frame);
  }

  void fail() {
    if (!_frames.isClosed) {
      _frames.addError(StateError('ws down'));
      unawaited(_frames.close());
    }
  }

  /// Cierra el stream sin error para simular un cierre ordenado.
  void finish() {
    if (!_frames.isClosed) unawaited(_frames.close());
  }

  @override
  Future<void> connect(
    Uri uri, {
    Map<String, String> headers = const {},
  }) async {
    connectCalls++;
    lastUri = uri;
    lastHeaders = headers;
    final error = connectError;
    if (error != null) throw error;
  }

  @override
  Future<void> close() async {
    if (closed) return;
    closed = true;
    if (!_frames.isClosed) await _frames.close();
  }
}

/// Crea un canal falso nuevo por conexión.
final class FakeEventChannelFactory {
  FakeEventChannelFactory({this.connectError});

  /// Error que se copia a cada canal nuevo para simular fallos de conexión.
  Object? connectError;

  final List<FakeEventChannel> channels = <FakeEventChannel>[];

  FakeEventChannel get last => channels.last;

  FakeEventChannel call() {
    final channel = FakeEventChannel()..connectError = connectError;
    channels.add(channel);
    return channel;
  }
}

/// Caplet falso en una ruta fija.
final class FakeCapletStore implements ICapletStore {
  String? content;
  int deleteCalls = 0;
  String path = '/tmp/dd_bettercap_test/engine.cap';

  /// Si no es `null`, [write] lanza este error.
  Object? writeError;

  @override
  Future<BettercapCaplet> write(String value) async {
    final error = writeError;
    if (error != null) throw error;
    content = value;
    return BettercapCaplet(
      path: path,
      delete: () async {
        deleteCalls++;
      },
    );
  }
}

/// Asigna siempre el mismo puerto.
final class FakePortAllocator implements IPortAllocator {
  FakePortAllocator([this.port = 18080]);

  final int port;

  @override
  Future<int> allocate() async => port;
}

/// Fuente de interfaces falsa.
final class FakeInterfacesSource implements INetworkInterfacesSource {
  FakeInterfacesSource([this.result = const Success(<BettercapInterface>[])]);

  Result<List<BettercapInterface>> result;

  @override
  Future<Result<List<BettercapInterface>>> list() async => result;
}

/// Handle de exportación falso.
final class FakeExporterHandle implements IBettercapEventExporterHandle {
  FakeExporterHandle({this.path = '/var/log/dry_devil/bettercap/run.jsonl'});

  @override
  final String path;

  final List<String> added = <String>[];
  int flushCalls = 0;
  int closeCalls = 0;

  @override
  int get bytesWritten => added.fold(0, (sum, value) => sum + value.length);

  @override
  bool get isTruncated => false;

  @override
  AppError? get error => null;

  @override
  void add(String rawJson) => added.add(rawJson);

  @override
  Future<void> flush() async {
    flushCalls++;
  }

  @override
  Future<void> close() async {
    closeCalls++;
  }
}

/// Exportador falso que devuelve el handle configurado.
final class FakeEventExporter implements IBettercapEventExporter {
  FakeEventExporter({FakeExporterHandle? handle})
    : handle = handle ?? FakeExporterHandle();

  final FakeExporterHandle handle;
  String? lastRunId;
  String? lastDirectory;
  int openCalls = 0;
  AppError? openError;

  @override
  Future<Result<IBettercapEventExporterHandle>> open({
    required String runId,
    required String directory,
  }) async {
    openCalls++;
    lastRunId = runId;
    lastDirectory = directory;
    final error = openError;
    if (error != null) return Failure(error);
    return Success(handle);
  }
}

/// Coordinador de apagado falso.
final class FakeShutdownCoordinator implements IAppShutdownCoordinator {
  final List<ShutdownCallback> callbacks = <ShutdownCallback>[];
  int runCalls = 0;

  @override
  void register(ShutdownCallback callback) => callbacks.add(callback);

  @override
  void unregister(ShutdownCallback callback) => callbacks.remove(callback);

  @override
  Future<void> run() async {
    runCalls++;
    while (callbacks.isNotEmpty) {
      await callbacks.removeLast()();
    }
  }
}

/// Persistencia falsa de ejecuciones.
final class FakeRunRecorder implements IBettercapRunRecorder {
  final List<BettercapRun> runs = <BettercapRun>[];
  AppError? error;

  @override
  Future<Result<void>> record(BettercapRun run) async {
    final failure = error;
    if (failure != null) return Failure(failure);
    runs.add(run);
    return const Success<void>(null);
  }
}

/// Temporizador falso disparable desde el test.
final class FakeTimer implements BettercapTimer {
  FakeTimer(this.duration, this.callback);

  final Duration duration;
  final void Function() callback;
  bool active = true;

  @override
  bool get isActive => active;

  @override
  void cancel() => active = false;

  void fire() {
    if (!active) return;
    active = false;
    callback();
  }
}

/// Factory de temporizadores falsos.
final class FakeTimerFactory {
  final List<FakeTimer> timers = <FakeTimer>[];

  bool get hasActive => timers.any((timer) => timer.active);

  BettercapTimer create(Duration duration, void Function() callback) {
    final timer = FakeTimer(duration, callback);
    timers.add(timer);
    return timer;
  }
}

/// Espera inmediata para preflight/readiness.
Future<void> immediateDelay(Duration duration) async {}

/// Espera controlada: las duraciones de un segundo o más quedan pendientes.
///
/// Se usa para probar `cancelDiscovery()` sin dormir 15 s.
final class ControlledDelay {
  Completer<void>? _pending;

  Future<void> call(Duration duration) {
    if (duration.inSeconds < 1) return Future<void>.value();
    final completer = Completer<void>();
    _pending = completer;
    return completer.future;
  }

  void release() {
    final pending = _pending;
    if (pending != null && !pending.isCompleted) pending.complete();
    _pending = null;
  }
}
