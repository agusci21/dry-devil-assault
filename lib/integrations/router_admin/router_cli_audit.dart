import 'dart:async';
import 'dart:convert';

import 'package:dry_devil/core/entities/router_audit_log_line.dart';
import 'package:dry_devil/core/entities/router_audit_tool.dart';
import 'package:dry_devil/integrations/process/i_process_runner.dart';
import 'package:dry_devil/integrations/router_admin/i_router_cli_audit.dart';

export 'package:dry_devil/integrations/router_admin/i_router_cli_audit.dart';

/// Ejecuta `nmap` y `nuclei` en streaming, saneando secretos.
final class RouterCliAudit implements IRouterCliAudit {
  RouterCliAudit({required IProcessRunner processRunner})
    : _processRunner = processRunner;

  final IProcessRunner _processRunner;

  static final RegExp _nmapCredential = RegExp(
    r"Found valid credentials '([^:']+):([^']*)'",
  );
  static final RegExp _passwordValue = RegExp(
    r'(password|passwd|pwd)(\s*[:=]\s*)\S+',
    caseSensitive: false,
  );
  static final RegExp _authorizationHeader = RegExp(
    r'(authorization\s*:\s*)\S+',
    caseSensitive: false,
  );

  @override
  Future<RouterCliAuditOutcome> run(
    RouterCliAuditRequest request, {
    required void Function(RouterAuditLogLine) onLine,
  }) {
    return switch (request.tool) {
      RouterAuditTool.nmap => _runNmap(request, onLine),
      RouterAuditTool.nuclei => _runNuclei(request, onLine),
      _ => Future.value(
        const RouterCliAuditOutcome(
          conclusive: false,
          findings: [],
          summary: 'Herramienta no soportada.',
          error: 'router_tool_not_supported',
        ),
      ),
    };
  }

  Future<RouterCliAuditOutcome> _runNmap(
    RouterCliAuditRequest request,
    void Function(RouterAuditLogLine) onLine,
  ) async {
    final findings = <RouterCliAuditFinding>[];
    try {
      final stream = await _runStreaming(
        executable: 'nmap',
        arguments: [
          '-Pn',
          '-p',
          request.ports.join(','),
          '--script',
          'http-default-accounts',
          '--script-timeout',
          '90s',
          '--host-timeout',
          '120s',
          request.gateway,
        ],
        timeout: request.timeout,
        onStdout: (line) {
          _collectNmapCredentials(line, findings);
          onLine(RouterAuditLogLine(text: _sanitize(line)));
        },
        onStderr: (line) {
          onLine(RouterAuditLogLine(text: _sanitize(line), isError: true));
        },
      );

      final summary = stream.timedOut
          ? 'Nmap excedió el tiempo y se detuvo.'
          : findings.isEmpty
          ? 'Nmap finalizó sin credenciales por defecto.'
          : 'Nmap encontró credenciales por defecto.';
      return RouterCliAuditOutcome(
        conclusive: findings.isNotEmpty,
        findings: List.unmodifiable(findings),
        summary: summary,
        timedOut: stream.timedOut,
        exitCode: stream.exitCode,
      );
    } catch (error) {
      return RouterCliAuditOutcome(
        conclusive: false,
        findings: List.unmodifiable(findings),
        summary: 'No se pudo ejecutar Nmap.',
        error: '$error',
      );
    }
  }

  Future<RouterCliAuditOutcome> _runNuclei(
    RouterCliAuditRequest request,
    void Function(RouterAuditLogLine) onLine,
  ) async {
    final findings = <RouterCliAuditFinding>[];
    try {
      final stream = await _runStreaming(
        executable: 'nuclei',
        arguments: [
          '-u',
          'http://${request.gateway}',
          '-tags',
          'default-login,router',
          '-jsonl',
          '-silent',
          '-nc',
          '-timeout',
          '10',
          '-retries',
          '0',
        ],
        timeout: request.timeout,
        onStdout: (line) {
          _collectNucleiFinding(line, findings, onLine);
        },
        onStderr: (line) {
          onLine(RouterAuditLogLine(text: _sanitize(line), isError: true));
        },
      );

      final summary = stream.timedOut
          ? 'Nuclei excedió el tiempo y se detuvo.'
          : findings.isEmpty
          ? 'Nuclei finalizó sin hallazgos.'
          : 'Nuclei finalizó con ${findings.length} hallazgo(s).';
      return RouterCliAuditOutcome(
        conclusive: false,
        findings: List.unmodifiable(findings),
        summary: summary,
        timedOut: stream.timedOut,
        exitCode: stream.exitCode,
      );
    } catch (error) {
      return RouterCliAuditOutcome(
        conclusive: false,
        findings: List.unmodifiable(findings),
        summary: 'No se pudo ejecutar Nuclei.',
        error: '$error',
      );
    }
  }

  void _collectNmapCredentials(
    String line,
    List<RouterCliAuditFinding> findings,
  ) {
    for (final match in _nmapCredential.allMatches(line)) {
      final user = match.group(1);
      if (user == null) continue;
      findings.add(
        RouterCliAuditFinding(
          title: 'Credenciales por defecto (Nmap: $user)',
          detail:
              'Nmap encontró una credencial válida para el usuario $user. '
              'La contraseña no se muestra.',
          severity: RouterCliSeverity.critical,
        ),
      );
    }
  }

  void _collectNucleiFinding(
    String line,
    List<RouterCliAuditFinding> findings,
    void Function(RouterAuditLogLine) onLine,
  ) {
    Map<String, dynamic>? json;
    try {
      final decoded = jsonDecode(line.trim());
      if (decoded is Map<String, dynamic>) {
        json = decoded;
      }
    } catch (_) {
      json = null;
    }
    if (json == null) {
      onLine(RouterAuditLogLine(text: _sanitize(line)));
      return;
    }

    final info = json['info'];
    if (info is! Map<String, dynamic>) return;

    final name = _sanitize(_asString(info['name']) ?? 'hallazgo');
    final severity = _asString(info['severity']) ?? 'info';
    final matchedAt = _sanitize(
      _asString(json['matched-at']) ?? 'sin objetivo',
    );

    findings.add(
      RouterCliAuditFinding(
        title: 'Nuclei: $name',
        detail: 'Severidad $severity · $matchedAt',
        severity: _mapSeverity(severity),
      ),
    );
    onLine(RouterAuditLogLine(text: '[$severity] $name'));

    final extracted = json['extracted-results'];
    final hasExtracted = _hasExtracted(extracted);
    if (hasExtracted) {
      onLine(const RouterAuditLogLine(text: 'Resultados extraídos ocultos'));
    }
  }

  RouterCliSeverity _mapSeverity(String severity) {
    return switch (severity.toLowerCase()) {
      'critical' || 'high' => RouterCliSeverity.critical,
      'medium' => RouterCliSeverity.warning,
      _ => RouterCliSeverity.info,
    };
  }

  bool _hasExtracted(Object? extracted) {
    if (extracted is List) return extracted.isNotEmpty;
    if (extracted is String) return extracted.trim().isNotEmpty;
    return false;
  }

  String? _asString(Object? value) {
    if (value == null) return null;
    if (value is String) return value;
    return '$value';
  }

  String _sanitize(String line) {
    var sanitized = line;
    for (final match in _nmapCredential.allMatches(line)) {
      final user = match.group(1);
      if (user == null) continue;
      sanitized = sanitized.replaceFirst(
        match.group(0)!,
        "Found valid credentials '$user:***'",
      );
    }
    sanitized = sanitized.replaceAllMapped(
      _passwordValue,
      (match) => '${match.group(1)}${match.group(2)}***',
    );
    sanitized = sanitized.replaceAllMapped(
      _authorizationHeader,
      (match) => '${match.group(1)}***',
    );
    return sanitized;
  }

  Future<({int exitCode, bool timedOut})> _runStreaming({
    required String executable,
    required List<String> arguments,
    required Duration timeout,
    required void Function(String line) onStdout,
    required void Function(String line) onStderr,
  }) async {
    final handle = await _processRunner.start(executable, arguments);
    var timedOut = false;
    final timer = Timer(timeout, () {
      timedOut = true;
      handle.interrupt();
    });

    final stdoutDone = Completer<void>();
    final stderrDone = Completer<void>();
    final subscriptions = <StreamSubscription<String>>[
      handle.stdoutLines.listen(
        onStdout,
        onDone: stdoutDone.complete,
        onError: (Object _) {
          if (!stdoutDone.isCompleted) stdoutDone.complete();
        },
      ),
      handle.stderrLines.listen(
        onStderr,
        onDone: stderrDone.complete,
        onError: (Object _) {
          if (!stderrDone.isCompleted) stderrDone.complete();
        },
      ),
    ];

    try {
      final exitCode = await handle.exitCode;
      await Future.wait([stdoutDone.future, stderrDone.future])
          .timeout(const Duration(seconds: 2), onTimeout: () => const <void>[]);
      return (exitCode: exitCode, timedOut: timedOut);
    } finally {
      timer.cancel();
      for (final subscription in subscriptions) {
        await subscription.cancel();
      }
    }
  }
}
