import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/result/result.dart';

void main() {
  group('Result', () {
    test('Success is success and exposes value', () {
      const r = Success<int>(42);
      expect(r.isSuccess, isTrue);
      expect(r.isFailure, isFalse);
      expect(r.valueOrNull, 42);
      expect(r.errorOrNull, isNull);
    });

    test('Failure is failure and exposes error', () {
      const r = Failure<int>(NotFound('x'));
      expect(r.isSuccess, isFalse);
      expect(r.isFailure, isTrue);
      expect(r.valueOrNull, isNull);
      expect(r.errorOrNull, isA<NotFound>());
    });

    test('fold routes success', () {
      const r = Success<String>('ok');
      final out = r.fold(
        onSuccess: (v) => 's:$v',
        onFailure: (e) => 'f:${e.code}',
      );
      expect(out, 's:ok');
    });

    test('fold routes failure', () {
      const r = Failure<String>(GenericError());
      final out = r.fold(
        onSuccess: (v) => 's:$v',
        onFailure: (e) => 'f:${e.code}',
      );
      expect(out, 'f:unexpected_error');
    });
  });
}
