import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/errors/app_error.dart';

void main() {
  group('AppError', () {
    test('NotFound exposes code and message', () {
      final e = NotFound('thing_not_found');
      expect(e.code, 'thing_not_found');
      expect(e.message, 'thing_not_found');
      expect(e.toString(), 'NotFound(thing_not_found)');
    });

    test('InvalidOperation exposes code and message', () {
      final e = InvalidOperation('scan_in_progress');
      expect(e.code, 'scan_in_progress');
      expect(e.message, 'scan_in_progress');
    });

    test('CouldNotExecute without details uses code as message', () {
      final e = CouldNotExecute('cmd_failed');
      expect(e.code, 'cmd_failed');
      expect(e.message, 'cmd_failed');
    });

    test('CouldNotExecute with details appends them', () {
      final e = CouldNotExecute('cmd_failed', details: 'boom');
      expect(e.message, 'cmd_failed: boom');
    });

    test('GenericError has unexpected_error code', () {
      final e = GenericError();
      expect(e.code, 'unexpected_error');
      expect(e.message, 'unexpected_error');
    });

    test('UnexpectedError carries details', () {
      final e = UnexpectedError('oops');
      expect(e.code, 'unexpected_error');
      expect(e.message, 'unexpected_error: oops');
    });
  });
}
