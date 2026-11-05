import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/integrations/logging/log_redactor.dart';

void main() {
  test('redacts separate secret flag values', () {
    expect(
      LogRedactor.redactArguments([
        'tool',
        '--password',
        'hunter2',
        '--token=abc',
        '--secret',
        'def',
      ]),
      ['tool', '--password', '***', '--token=***', '--secret', '***'],
    );
  });

  test('redacts inline key=value secrets', () {
    expect(
      LogRedactor.redactArguments([
        '--script-args',
        'user=admin,password=s3cr3t,token=xyz',
      ]),
      ['--script-args', 'user=admin,password=***,token=***'],
    );
  });

  test('redacts URL userinfo and leaves normal arguments untouched', () {
    expect(
      LogRedactor.redactArguments([
        'https://admin:pass@example.com/path',
        'scan',
        '-sS',
        '10.0.0.0/24',
      ]),
      ['https://***@example.com/path', 'scan', '-sS', '10.0.0.0/24'],
    );
  });

  test('redactValue handles every inline pattern independently', () {
    expect(LogRedactor.redactValue('--api-key=123'), '--api-key=***');
    expect(LogRedactor.redactValue('pass=123'), 'pass=***');
    expect(
      LogRedactor.redactValue('postgres://u:p@db/x'),
      'postgres://***@db/x',
    );
    expect(LogRedactor.redactValue('plain'), 'plain');
  });
}
