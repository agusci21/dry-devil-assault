import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/logging/app_log_entry.dart';
import 'package:dry_devil/core/logging/app_log_level.dart';

void main() {
  final timestamp = DateTime.utc(2026, 10, 22, 15, 4, 5, 123);

  test('serializes timestamp, level, event, message, context and data', () {
    final entry = AppLogEntry(
      timestamp: timestamp,
      level: AppLogLevel.error,
      event: 'process.finish',
      message: 'nmap falló.',
      context: const <String, Object?>{'pid': 42, 'session': 'abc'},
      data: const <String, Object?>{'exitCode': 1},
    );

    expect(entry.toJson(), <String, Object?>{
      'ts': '2026-10-22T15:04:05.123Z',
      'level': 'error',
      'event': 'process.finish',
      'message': 'nmap falló.',
      'pid': 42,
      'session': 'abc',
      'data': <String, Object?>{'exitCode': 1},
    });
  });

  test('omits data when it is empty', () {
    final entry = AppLogEntry(
      timestamp: timestamp,
      level: AppLogLevel.info,
      event: 'app.ready',
      message: 'listo',
    );

    expect(entry.toJson().containsKey('data'), isFalse);
  });

  test('converts local timestamps to UTC and emits one JSON line', () {
    final local = timestamp.toLocal();
    final entry = AppLogEntry(
      timestamp: local,
      level: AppLogLevel.warning,
      event: 'app.test',
      message: 'hola',
    );

    final decoded = jsonDecode(entry.toJsonLine()) as Map<String, dynamic>;
    expect(decoded['ts'], endsWith('Z'));
    expect(decoded['level'], 'warning');
  });
}
