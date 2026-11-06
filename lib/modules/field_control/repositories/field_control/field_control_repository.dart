import 'dart:convert';
import 'dart:io';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/integrations/process/i_process_runner.dart';
import 'package:dry_devil/modules/field_control/entities/field_service.dart';
import 'package:dry_devil/modules/field_control/entities/field_service_status.dart';
import 'package:dry_devil/modules/field_control/repositories/field_control/i_field_control_repository.dart';
import 'package:dry_devil/modules/field_control/repositories/field_control/query/read_field_status_query.dart';
import 'package:dry_devil/modules/field_control/repositories/field_control/query/run_field_action_query.dart';

/// `IFieldControlRepository` over [IProcessRunner] and the `dry-devil-*`
/// scripts installed in [/usr/local/sbin].
final class FieldControlRepository implements IFieldControlRepository {
  FieldControlRepository({
    required IProcessRunner processRunner,
    String scriptsDirectory = '/usr/local/sbin',
  }) : _processRunner = processRunner,
       _scriptsDirectory = scriptsDirectory;

  static const String statusErrorCode = 'field_status_failed';
  static const String actionUnavailableCode = 'field_action_unavailable';
  static const String actionInvalidCode = 'field_action_invalid';
  static const String actionDeniedCode = 'field_action_denied';
  static const String actionFailedCode = 'field_action_failed';

  final IProcessRunner _processRunner;
  final String _scriptsDirectory;

  @override
  Future<Result<FieldServiceStatus>> readStatus(
    ReadFieldStatusQuery query,
  ) async {
    final service = query.service;
    if (!service.supportsStatus) {
      return Success<FieldServiceStatus>(
        FieldServiceStatus(
          service,
          installed: true,
          enabled: true,
          active: false,
          detail: 'sin estado',
        ),
      );
    }

    try {
      final result = await _processRunner.run(_executable(service), const [
        'status',
        '--json',
      ]);
      // 127 means the shell could not find the script at all.
      if (result.exitCode == 127) {
        return Success<FieldServiceStatus>(_notInstalled(service));
      }

      final json = _tryParseJson(result.stdout);
      if (json == null) {
        return Failure<FieldServiceStatus>(
          CouldNotExecute(statusErrorCode, details: _details(result)),
        );
      }

      if (result.exitCode == 3) {
        // Valid JSON plus exit 3: the script exists but its dependency is
        // missing. The status is still usable, just not installed/available.
        return Success<FieldServiceStatus>(
          _statusFromJson(service, json, installedOverride: false),
        );
      }
      if (result.exitCode != 0) {
        return Failure<FieldServiceStatus>(
          CouldNotExecute(statusErrorCode, details: _details(result)),
        );
      }

      return Success<FieldServiceStatus>(_statusFromJson(service, json));
    } on ProcessException {
      return Success<FieldServiceStatus>(_notInstalled(service));
    } catch (error) {
      return Failure<FieldServiceStatus>(
        CouldNotExecute(statusErrorCode, details: '$error'),
      );
    }
  }

  @override
  Future<Result<void>> run(RunFieldActionQuery query) async {
    final arguments = <String>[query.action];
    // `dry-devil-field prepare` only emits JSON with the explicit flag.
    if (query.service == FieldService.field && query.action == 'prepare') {
      arguments.add('--json');
    }
    if (query.seconds != null) {
      arguments.add('--seconds=${query.seconds}');
    }

    try {
      final result = await _processRunner.run(
        _executable(query.service),
        arguments,
      );
      return switch (result.exitCode) {
        0 => const Success<void>(null),
        2 => const Failure<void>(InvalidOperation(actionInvalidCode)),
        3 => const Failure<void>(NotFound(actionUnavailableCode)),
        4 => const Failure<void>(CouldNotExecute(actionDeniedCode)),
        _ => Failure<void>(
          CouldNotExecute(actionFailedCode, details: _details(result)),
        ),
      };
    } on ProcessException catch (error) {
      return Failure<void>(
        CouldNotExecute(actionFailedCode, details: '$error'),
      );
    } catch (error) {
      return Failure<void>(
        CouldNotExecute(actionFailedCode, details: '$error'),
      );
    }
  }

  String _executable(FieldService service) =>
      '$_scriptsDirectory/${service.scriptName}';

  static FieldServiceStatus _notInstalled(FieldService service) =>
      FieldServiceStatus(service, supported: false, detail: 'no instalado');

  /// Parses a JSON object, returning `null` on empty, invalid or non-object
  /// output.
  static Map<String, dynamic>? _tryParseJson(String stdout) {
    final trimmed = stdout.trim();
    if (trimmed.isEmpty) {
      return null;
    }
    try {
      final decoded = jsonDecode(trimmed);
      return decoded is Map<String, dynamic> ? decoded : null;
    } on FormatException {
      return null;
    }
  }

  static FieldServiceStatus _statusFromJson(
    FieldService service,
    Map<String, dynamic> json, {
    bool? installedOverride,
  }) {
    return FieldServiceStatus(
      service,
      installed: installedOverride ?? _asBool(json['installed']),
      enabled: _asBool(json['enabled']),
      active: _asBool(json['active']),
      detail: json['detail'] is String ? json['detail'] as String : '',
      remainingSeconds: _asInt(json['remaining'] ?? json['remainingSeconds']),
      supported: _asBoolDefault(json['supported'], true),
      mode: json['mode'] is String ? json['mode'] as String : '',
      rebootRequired: _asBoolDefault(json['reboot_required'], false),
    );
  }

  static bool _asBool(Object? value) => value is bool ? value : false;

  /// Igual que [_asBool], pero devuelve [fallback] si falta o no es bool.
  static bool _asBoolDefault(Object? value, bool fallback) =>
      value is bool ? value : fallback;

  static int _asInt(Object? value) {
    if (value is int) {
      return value;
    }
    if (value is num) {
      return value.toInt();
    }
    return 0;
  }

  /// Error detail: trimmed stderr when present, otherwise the exit code.
  static String _details(CommandResult result) {
    if (result.stderrTrimmed.isEmpty) {
      return 'exit_code=${result.exitCode}';
    }
    return result.stderrTrimmed;
  }
}
