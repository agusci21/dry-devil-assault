// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/logging/i_app_logger.dart';
import 'package:dry_devil/core/logging/noop_app_logger.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/trusted_devices/integrations/bt/bt_adapter.dart';
import 'package:dry_devil/modules/trusted_devices/integrations/bt/bt_helper_scripts.dart';

/// Puente RFCOMM del canal de confianza.
///
/// Publica los helpers Python en `<rootPath>/bt/` y arranca el listener que
/// reenvía las conexiones RFCOMM al `TrustHttpServer` local. Corre como el
/// usuario de la app (root en la Pi). Si `python3` falta, no hay adaptador o
/// el bind RFCOMM requiere privilegios, el fallo se loguea y nunca tumba la
/// app: el servidor HTTP sigue disponible por su cuenta.
final class BtTrustBridge {
  BtTrustBridge({
    required String rootPath,
    String pythonExecutable = 'python3',
    IBtAdapter? adapter,
    IAppLogger logger = const NoopAppLogger(),
  }) : _rootPath = rootPath,
       _pythonExecutable = pythonExecutable,
       _adapter = adapter,
       _logger = logger;

  static const String bridgeFileName = 'bt_trust_bridge.py';
  static const String clientFileName = 'bt_trust_client.py';

  /// Código estable cuando el puente no se pudo publicar o arrancar.
  static const String startFailedCode = 'trust_bt_bridge_failed';

  static const Duration _stopTimeout = Duration(seconds: 2);
  static const Duration _forceKillTimeout = Duration(seconds: 1);

  final String _rootPath;
  final String _pythonExecutable;
  final IBtAdapter? _adapter;
  final IAppLogger _logger;

  Process? _process;
  StreamSubscription<String>? _stdoutSubscription;
  StreamSubscription<String>? _stderrSubscription;
  bool _running = false;
  bool _stopping = false;

  /// `true` mientras el proceso del puente está vivo.
  bool get isRunning => _running && _process != null;

  /// Ruta del helper cliente que usa el canal Bluetooth.
  String get clientScriptPath => '$_btDirectory/$clientFileName';

  /// Raíz de la app donde se publican los scripts.
  String get rootPath => _rootPath;

  String get _btDirectory => '$_rootPath/bt';

  String get _bridgeScriptPath => '$_btDirectory/$bridgeFileName';

  /// Publica los scripts y arranca el listener RFCOMM.
  ///
  /// Idempotente mientras el proceso siga vivo. Los fallos de escritura o de
  /// arranque se devuelven como `Failure`, nunca como excepción.
  Future<Result<bool>>? _starting;

  /// Publica los helpers y arranca el listener RFCOMM.
  ///
  /// Es idempotente mientras el proceso siga vivo. Reintentos concurrentes
  /// comparten el mismo futuro para no abrir dos puentes sobre el canal 2.
  Future<Result<bool>> start({required int targetPort}) {
    if (isRunning) return Future<Result<bool>>.value(const Success(true));
    final pending = _starting;
    if (pending != null) return pending;
    _stopping = false;
    final future = _start(targetPort);
    _starting = future;
    return future.whenComplete(() {
      if (identical(_starting, future)) _starting = null;
    });
  }

  /// Cuerpo real de [start]; el wrapper serializa los reintentos.
  Future<Result<bool>> _start(int targetPort) async {
    if (targetPort < 1 || targetPort > 65535) {
      _logger.warning(
        startFailedCode,
        'Puerto invalido para el puente Bluetooth.',
        data: <String, Object?>{'port': targetPort},
      );
      return const Failure<bool>(
        CouldNotExecute(startFailedCode, details: 'invalid port'),
      );
    }
    if (isRunning) return const Success(true);

    // El bind RFCOMM acepta conexiones entrantes, pero BlueZ puede haber
    // apagado `connectable` al cerrar una ventana discoverable. Reafirmamos
    // power/pairable/connectable antes de publicar el canal.
    final adapterState = await _adapter?.ensureReady(powerOn: false);
    if (adapterState != null && !adapterState.ready) {
      _logger.warning(
        'trust_bt_bridge_adapter_not_ready',
        'El adaptador Bluetooth no está listo; el puente RFCOMM puede fallar.',
        data: adapterState.toMap(),
      );
    }

    try {
      await _publishScripts();
    } on Object catch (error) {
      _logger.warning(
        startFailedCode,
        'No se pudieron publicar los helpers Bluetooth.',
        data: <String, Object?>{'root': _btDirectory, 'error': '$error'},
      );
      return Failure<bool>(CouldNotExecute(startFailedCode, details: '$error'));
    }

    if (_stopping) {
      return const Failure<bool>(
        CouldNotExecute(startFailedCode, details: 'stopped'),
      );
    }

    try {
      // Un hot restart deja el proceso Python anterior huérfano y el nuevo no
      // puede hacer bind del canal 2 (`Address already in use`). Se mata solo
      // el puente de este mismo root path, nunca el de otra instalación.
      await _killStaleBridge();
      if (_stopping) {
        return const Failure<bool>(
          CouldNotExecute(startFailedCode, details: 'stopped'),
        );
      }
      final process = await Process.start(_pythonExecutable, <String>[
        _bridgeScriptPath,
        '--channel',
        '${BtHelperScripts.channel}',
        '--port',
        '$targetPort',
      ], workingDirectory: '/');
      _process = process;
      _running = true;
      _stdoutSubscription = process.stdout
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .listen(
            (line) => _logger.info('trust_bt_bridge_stdout', line),
            onError: (Object error) => _logger.warning(
              'trust_bt_bridge_stdout',
              'Error leyendo stdout del puente Bluetooth.',
              data: <String, Object?>{'error': '$error'},
            ),
            cancelOnError: false,
          );
      _stderrSubscription = process.stderr
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .listen(
            (line) => _logger.warning('trust_bt_bridge_stderr', line),
            onError: (Object error) => _logger.warning(
              'trust_bt_bridge_stderr',
              'Error leyendo stderr del puente Bluetooth.',
              data: <String, Object?>{'error': '$error'},
            ),
            cancelOnError: false,
          );

      unawaited(
        process.exitCode.then((code) {
          if (!identical(_process, process)) return;
          _process = null;
          _running = false;
          if (_stopping) {
            _logger.info(
              'trust_bt_bridge_stopped',
              'El puente Bluetooth termino.',
              data: <String, Object?>{'exit_code': code},
            );
          } else {
            _logger.warning(
              'trust_bt_bridge_exited',
              'El puente Bluetooth termino inesperadamente.',
              data: <String, Object?>{'exit_code': code},
            );
          }
        }),
      );

      _logger.info(
        'trust_bt_bridge_started',
        'Puente Bluetooth escuchando en RFCOMM.',
        data: <String, Object?>{
          'channel': BtHelperScripts.channel,
          'port': targetPort,
          'script': _bridgeScriptPath,
        },
      );
      return const Success(true);
    } on ProcessException catch (error) {
      _logger.warning(
        startFailedCode,
        'No se pudo ejecutar el puente Bluetooth.',
        data: <String, Object?>{'error': '$error'},
      );
      return Failure<bool>(CouldNotExecute(startFailedCode, details: '$error'));
    } on Object catch (error) {
      _logger.warning(
        startFailedCode,
        'Fallo inesperado al arrancar el puente Bluetooth.',
        data: <String, Object?>{'error': '$error'},
      );
      return Failure<bool>(CouldNotExecute(startFailedCode, details: '$error'));
    }
  }

  /// Mata un puente anterior del mismo root path tras un hot restart.
  ///
  /// `pkill` no se considera a sí mismo; el patrón incluye la ruta completa,
  /// así que no toca puentes de otra instalación ni el del daemon en la Pi
  /// cuando la GUI no llegó a abrir su propio servidor.
  Future<void> _killStaleBridge() async {
    try {
      final result = await Process.run('pkill', <String>[
        '-f',
        _bridgeScriptPath,
      ]);
      if (result.exitCode == 0) {
        _logger.info(
          'trust_bt_bridge_stale',
          'Se detuvo un puente Bluetooth anterior.',
          data: <String, Object?>{'script': _bridgeScriptPath},
        );
        await Future<void>.delayed(const Duration(milliseconds: 250));
      }
    } on Object {
      // Sin pkill se intenta el bind igual; el error queda en el log.
    }
  }

  /// Detiene el proceso, cierra stdin y espera con timeout. Idempotente.
  Future<void> stop() async {
    _stopping = true;
    final starting = _starting;
    if (starting != null) {
      try {
        await starting.timeout(_stopTimeout);
      } on Object {
        // Si el arranque no terminó, se corta el proceso conocido abajo y el
        // check de `_stopping` en `_start` evita uno nuevo.
      }
    }
    final process = _process;
    final stdoutSubscription = _stdoutSubscription;
    final stderrSubscription = _stderrSubscription;
    _stdoutSubscription = null;
    _stderrSubscription = null;
    _process = null;
    _running = false;

    await stdoutSubscription?.cancel();
    await stderrSubscription?.cancel();
    if (process == null) return;

    try {
      await process.stdin.close();
    } on Object {
      // El proceso pudo cerrar stdin antes; el kill sigue siendo necesario.
    }
    _killQuietly(process);
    try {
      await process.exitCode.timeout(_stopTimeout);
      return;
    } on TimeoutException {
      // Sigue vivo: se fuerza la salida.
    } on Object {
      return;
    }

    try {
      process.kill(ProcessSignal.sigkill);
    } on Object {
      // El proceso ya no existe.
    }
    try {
      await process.exitCode.timeout(_forceKillTimeout);
    } on Object {
      // No queda nada mas que hacer; stop nunca lanza.
    }
  }

  /// Escribe el script solo si cambió y repara su modo en cada arranque.
  Future<void> _publishScripts() async {
    await Directory(_btDirectory).create(recursive: true);
    await _publish(File(_bridgeScriptPath), BtHelperScripts.bridge, '700');
    await _publish(File(clientScriptPath), BtHelperScripts.client, '600');
  }

  static Future<void> _publish(File file, String content, String mode) async {
    await file.parent.create(recursive: true);
    var write = true;
    if (await file.exists()) {
      write = await file.readAsString() != content;
    }
    if (write) await file.writeAsString(content, flush: true);
    final chmod = await Process.run('chmod', <String>[mode, file.path]);
    if (chmod.exitCode != 0) {
      throw FileSystemException('chmod $mode failed', file.path);
    }
  }

  static void _killQuietly(Process process) {
    try {
      process.kill();
    } on Object {
      // El proceso ya termino.
    }
  }
}
