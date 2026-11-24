// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dry_devil/core/logging/i_app_logger.dart';
import 'package:dry_devil/core/logging/noop_app_logger.dart';
import 'package:dry_devil/modules/trusted_devices/integrations/mdns/i_mdns_publisher.dart';

/// Publica `_drydevil._tcp` con `avahi-publish-service`.
///
/// Es best-effort: si el binario o el daemon de Avahi no están disponibles, se
/// loguea un warning y el servidor de confianza sigue funcionando. El registro
/// TXT solo transporta la versión del servicio; nunca el `device_id`, la MAC ni
/// la IP.
final class AvahiMdnsPublisher implements IMdnsPublisher {
  AvahiMdnsPublisher({
    IAppLogger logger = const NoopAppLogger(),
    String? serviceName,
    Future<Process> Function(String executable, List<String> arguments)?
    processStarter,
  }) : _logger = logger,
       _serviceName = serviceName,
       _processStarter = processStarter ?? Process.start;

  /// Tipo de servicio DNS-SD que busca la app cliente.
  static const String serviceType = '_drydevil._tcp';

  /// Binario de Avahi que publica un servicio mDNS.
  static const String executable = 'avahi-publish-service';

  /// Límite del nombre visible del servicio.
  static const int maxServiceNameLength = 60;

  static const Duration _stopTimeout = Duration(seconds: 2);
  static const Duration _forceKillTimeout = Duration(seconds: 1);

  final IAppLogger _logger;
  final String? _serviceName;
  final Future<Process> Function(String, List<String>) _processStarter;

  Process? _process;
  StreamSubscription<String>? _stderrSubscription;
  bool _running = false;
  bool _stopping = false;
  Future<void>? _starting;

  /// `true` mientras el proceso de Avahi está vivo.
  bool get isRunning => _running && _process != null;

  /// Nombre que se anuncia por DNS-SD, ya truncado a [maxServiceNameLength].
  String get serviceName => _resolveServiceName();

  /// Arranca el publicador. Idempotente mientras el proceso siga vivo.
  ///
  /// Los fallos (binario ausente, daemon apagado, puerto inválido) se loguean
  /// y dejan el publicador inactivo; nunca se propagan.
  @override
  Future<void> start({required int port}) {
    if (isRunning) return Future<void>.value();
    final pending = _starting;
    if (pending != null) return pending;
    _stopping = false;
    final future = _start(port);
    _starting = future;
    return future.whenComplete(() {
      if (identical(_starting, future)) _starting = null;
    });
  }

  Future<void> _start(int port) async {
    if (port < 1 || port > 65535) {
      _logger.warning(
        'mdns_publish_unavailable',
        'Puerto invalido para publicar el servicio mDNS.',
        data: <String, Object?>{'port': port},
      );
      return;
    }
    if (isRunning) return;

    final name = _resolveServiceName();
    try {
      final process = await _processStarter(executable, <String>[
        '-s',
        name,
        serviceType,
        '$port',
        'version=1',
      ]);
      if (_stopping) {
        _killQuietly(process);
        return;
      }
      _process = process;
      _running = true;
      _listenStderr(process);
      unawaited(
        process.exitCode.then((code) {
          if (!identical(_process, process)) return;
          _process = null;
          _running = false;
          if (!_stopping && code != 0) {
            _logger.warning(
              'mdns_publish_exit',
              'El publicador mDNS termino inesperadamente.',
              data: <String, Object?>{'exit_code': code},
            );
          }
        }),
      );
      _logger.info(
        'mdns_publish_started',
        'Servicio mDNS publicado.',
        data: <String, Object?>{
          'service_type': serviceType,
          'port': port,
          'name': name,
        },
      );
    } on Object catch (error) {
      _process = null;
      _running = false;
      _logger.warning(
        'mdns_publish_unavailable',
        'avahi-publish-service no está instalado o no se pudo ejecutar; '
            'el descubrimiento mDNS queda deshabilitado.',
        data: <String, Object?>{'executable': executable, 'error': '$error'},
      );
    }
  }

  /// Escucha stderr para dejar trazas de Avahi sin romper el arranque.
  void _listenStderr(Process process) {
    late final StreamSubscription<String> subscription;
    subscription = process.stderr
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .listen(
          (line) {
            final trimmed = line.trim();
            if (trimmed.isEmpty) return;
            _logger.warning('mdns_publish_stderr', trimmed);
          },
          onError: (Object error) => _logger.warning(
            'mdns_publish_stderr',
            'Error leyendo stderr del publicador mDNS.',
            data: <String, Object?>{'error': '$error'},
          ),
          onDone: () {
            if (identical(_stderrSubscription, subscription)) {
              _stderrSubscription = null;
            }
          },
          cancelOnError: false,
        );
    _stderrSubscription = subscription;
  }

  /// Detiene el publicador. Idempotente; el cierre intencional no es error.
  @override
  Future<void> stop() async {
    _stopping = true;
    final starting = _starting;
    if (starting != null) {
      try {
        await starting.timeout(_stopTimeout);
      } on Object {
        // Si el arranque no termino, abajo se corta el proceso conocido.
      }
    }
    final process = _process;
    final stderrSubscription = _stderrSubscription;
    _process = null;
    _running = false;
    _stderrSubscription = null;

    await stderrSubscription?.cancel();
    if (process == null) return;

    // `kill()` sin señal es SIGTERM en Linux.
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

  String _resolveServiceName() {
    final configured = _serviceName?.trim();
    if (configured != null && configured.isNotEmpty) {
      return _truncate(configured);
    }
    final host = Platform.localHostname.trim();
    final base = host.isEmpty ? 'Dry Devil' : 'Dry Devil $host';
    return _truncate(base);
  }

  static String _truncate(String value) => value.length <= maxServiceNameLength
      ? value
      : value.substring(0, maxServiceNameLength);

  static void _killQuietly(Process process) {
    try {
      process.kill();
    } on Object {
      // El proceso ya termino.
    }
  }
}
