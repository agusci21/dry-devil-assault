import 'dart:async';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/integrations/openvas/i_gvm_bridge_client.dart';
import 'package:dry_devil/modules/openvas/entities/gvm_server.dart';
import 'package:dry_devil/modules/openvas/entities/openvas_endpoint.dart';
import 'package:dry_devil/modules/vulnerabilities/entities/vuln_finding.dart';
import 'package:dry_devil/modules/vulnerabilities/entities/vuln_run_session.dart';
import 'package:dry_devil/modules/vulnerabilities/entities/vuln_target.dart';
import 'package:dry_devil/modules/vulnerabilities/services/vuln_scan/gvm_finding_mapper.dart';

/// Ejecuta una detección OpenVAS contra el bridge y la expone como
/// [VulnRunSession].
///
/// No produce XML local: crea el scan en el bridge, hace polling cada
/// [pollInterval], publica el progreso/logs y entrega los hallazgos ya
/// mapeados. [stop] cancela el scan remoto de forma idempotente.
final class OpenVasDetectionRunner {
  OpenVasDetectionRunner({
    required IGvmBridgeClient client,
    GvmFindingMapper mapper = const GvmFindingMapper(),
    this.pollInterval = const Duration(seconds: 3),
    this.totalTimeout = const Duration(minutes: 60),
  }) : _client = client,
       _mapper = mapper;

  final IGvmBridgeClient _client;
  final GvmFindingMapper _mapper;

  /// Intervalo entre consultas de estado. No se solapan.
  final Duration pollInterval;

  /// Tope total de la detección antes de cancelar el scan remoto.
  final Duration totalTimeout;

  /// Crea el scan remoto y devuelve la sesión viva.
  ///
  /// Si `createScan` falla, el [AppError] se propaga sin transformar.
  Future<Result<VulnRunSession>> start(
    OpenVasEndpoint endpoint,
    VulnTarget target,
  ) async {
    final server = GvmServer(
      host: endpoint.host,
      port: endpoint.port,
      mode: endpoint.mode,
    );

    final created = await _client.createScan(server, target.toNmapText());
    switch (created) {
      case Failure<GvmScanSnapshot>(:final error):
        return Failure<VulnRunSession>(error);
      case Success<GvmScanSnapshot>(:final value):
        final run = _OpenVasRun(
          client: _client,
          server: server,
          scanId: value.scanId,
          mapper: _mapper,
          pollInterval: pollInterval,
          totalTimeout: totalTimeout,
        );
        return Success(run.start());
    }
  }
}

/// Estado mutable de una detección OpenVAS en curso.
final class _OpenVasRun {
  _OpenVasRun({
    required IGvmBridgeClient client,
    required GvmServer server,
    required String scanId,
    required GvmFindingMapper mapper,
    required Duration pollInterval,
    required Duration totalTimeout,
  }) : _client = client,
       _server = server,
       _scanId = scanId,
       _mapper = mapper,
       _pollInterval = pollInterval,
       _totalTimeout = totalTimeout;

  static const int _maxConsecutiveFailures = 3;

  final IGvmBridgeClient _client;
  final GvmServer _server;
  final String _scanId;
  final GvmFindingMapper _mapper;
  final Duration _pollInterval;
  final Duration _totalTimeout;

  final StreamController<String> _stdout = StreamController<String>.broadcast();
  final StreamController<String> _stderr = StreamController<String>.broadcast();
  final StreamController<double> _progress =
      StreamController<double>.broadcast();
  final Completer<int> _exitCode = Completer<int>();
  final Completer<List<VulnFinding>> _findings = Completer<List<VulnFinding>>();

  Timer? _pollTimer;
  Timer? _timeoutTimer;
  bool _polling = false;
  bool _ending = false;
  bool _closed = false;
  bool _cancelled = false;
  int _consecutiveFailures = 0;
  int? _lastProgress;
  String? _lastStatus;

  VulnRunSession start() {
    _pollTimer = Timer.periodic(_pollInterval, (_) => unawaited(_poll()));
    _timeoutTimer = Timer(_totalTimeout, _onTimeout);

    return VulnRunSession(
      stdoutLines: _stdout.stream,
      stderrLines: _stderr.stream,
      exitCode: _exitCode.future,
      stop: _stop,
      reportXml: Future<String?>.value(null),
      preParsedFindings: _findings.future,
      progress: _progress.stream,
    );
  }

  /// Cancelación solicitada por el operador. Idempotente.
  void _stop() {
    if (_closed) return;
    _cancelled = true;
    _ending = true;
    _cancelTimers();
    unawaited(_cancelRemoteScan());
    _emitLine('Cancelado');
    _complete(130, const <VulnFinding>[]);
    _close();
  }

  Future<void> _poll() async {
    if (_closed || _ending || _polling) return;
    _polling = true;
    try {
      final result = await _client.scanStatus(_server, _scanId);
      if (_closed || _ending) return;
      switch (result) {
        case Success<GvmScanSnapshot>(:final value):
          _handleSnapshot(value);
        case Failure<GvmScanSnapshot>(:final error):
          _handlePollFailure(error);
      }
    } on Object {
      if (!_closed && !_ending) {
        _handlePollFailure(const CouldNotExecute('openvas_status_failed'));
      }
    } finally {
      _polling = false;
    }
  }

  void _handleSnapshot(GvmScanSnapshot snapshot) {
    if (_closed || _ending) return;
    _consecutiveFailures = 0;

    final status = snapshot.status.toLowerCase();
    final progress = snapshot.progress.clamp(0, 100).toInt();
    final changed = status != _lastStatus || progress != _lastProgress;
    _lastStatus = status;
    _lastProgress = progress;

    if (changed) {
      _emitProgress(progress / 100);
      _emitLine('OpenVAS ${_statusLabel(status)} ($progress %).');
    }

    switch (status) {
      case 'done':
        unawaited(_finishDone());
      case 'stopped' || 'interrupted':
        _finishStopped(status);
      case 'failed':
        _finishError('La detección OpenVAS falló en el servidor.');
      default:
        break;
    }
  }

  void _handlePollFailure(AppError error) {
    if (_closed || _ending) return;
    _consecutiveFailures++;
    if (_consecutiveFailures < _maxConsecutiveFailures) {
      _emitError(
        'No se pudo consultar el estado '
        '($_consecutiveFailures/$_maxConsecutiveFailures): ${error.message}',
      );
      return;
    }
    _finishError('Se perdió la conexión con el bridge OpenVAS.');
  }

  Future<void> _finishDone() async {
    if (_closed || _ending) return;
    _ending = true;
    _cancelTimers();
    _emitLine('Detección OpenVAS completada; leyendo reporte.');

    Result<List<GvmReportFinding>> report;
    try {
      report = await _client.report(_server, _scanId);
    } on Object {
      report = const Failure<List<GvmReportFinding>>(
        CouldNotExecute('openvas_report_failed'),
      );
    }
    if (_closed) return;

    switch (report) {
      case Success<List<GvmReportFinding>>(:final value):
        final findings = _mapper.mapGvmFindings(value);
        _emitLine('Hallazgos OpenVAS: ${findings.length}.');
        _complete(0, findings);
      case Failure<List<GvmReportFinding>>(:final error):
        _emitError('No se pudo leer el reporte: ${error.message}');
        _complete(1, const <VulnFinding>[]);
    }
    _close();
  }

  void _finishStopped(String status) {
    if (_closed || _ending) return;
    _ending = true;
    _cancelTimers();
    final code = _cancelled ? 130 : 1;
    _emitLine('La detección OpenVAS terminó ${_statusLabel(status)}.');
    _complete(code, const <VulnFinding>[]);
    _close();
  }

  void _finishError(String message) {
    if (_closed || _ending) return;
    _ending = true;
    _cancelTimers();
    _emitError(message);
    _complete(1, const <VulnFinding>[]);
    _close();
  }

  void _onTimeout() {
    if (_closed || _ending) return;
    _ending = true;
    _cancelTimers();
    unawaited(_cancelRemoteScan());
    _emitError('La detección OpenVAS superó el tiempo máximo');
    _complete(1, const <VulnFinding>[]);
    _close();
  }

  /// Fuerza la cancelación remota sin bloquear el cierre local.
  ///
  /// El cliente normaliza sus fallos en [Result]; este `try` es solo una red de
  /// seguridad para que una implementación defectuosa no deje un error async
  /// sin manejar.
  Future<void> _cancelRemoteScan() async {
    try {
      await _client.cancel(_server, _scanId);
    } on Object {
      // El cierre local ya ocurrió; no hay nada más que hacer.
    }
  }

  void _complete(int code, List<VulnFinding> findings) {
    if (!_exitCode.isCompleted) _exitCode.complete(code);
    if (!_findings.isCompleted) _findings.complete(findings);
  }

  void _cancelTimers() {
    _pollTimer?.cancel();
    _pollTimer = null;
    _timeoutTimer?.cancel();
    _timeoutTimer = null;
  }

  void _close() {
    if (_closed) return;
    _closed = true;
    _cancelTimers();
    unawaited(_stdout.close());
    unawaited(_stderr.close());
    unawaited(_progress.close());
  }

  void _emitLine(String line) {
    if (_closed || _stdout.isClosed) return;
    _stdout.add(line);
  }

  void _emitError(String line) {
    if (_closed || _stderr.isClosed) return;
    _stderr.add(line);
  }

  void _emitProgress(double value) {
    if (_closed || _progress.isClosed) return;
    _progress.add(value.clamp(0.0, 1.0).toDouble());
  }

  String _statusLabel(String status) {
    return switch (status) {
      'queued' => 'en cola',
      'running' => 'en ejecución',
      'done' => 'completado',
      'stopped' => 'detenido',
      'interrupted' => 'interrumpido',
      'failed' => 'fallido',
      _ => status,
    };
  }
}
