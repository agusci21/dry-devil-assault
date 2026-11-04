import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/errors/app_error.dart';
import 'package:dry_devil/core/result/result.dart';
import 'package:dry_devil/modules/control_api/services/operations/control_arguments.dart';

void main() {
  const arguments = ControlArguments({
    'text': 'hello',
    'number': 4,
    'flag': true,
    'wrongText': 1,
    'wrongNumber': '4',
    'wrongFlag': 'true',
  });

  group('ControlArguments.string', () {
    test('returns the string value', () {
      expect(arguments.string('text').valueOrNull, 'hello');
    });

    test('returns the fallback when the value is missing', () {
      expect(arguments.string('missing', fallback: 'x').valueOrNull, 'x');
    });

    test('fails when the value is missing and there is no fallback', () {
      final result = arguments.string('missing');

      expect(result, isA<Failure<String>>());
      expect(result.errorOrNull, isA<InvalidOperation>());
      expect(result.errorOrNull?.code, 'invalid_argument:missing');
    });

    test('fails when the value has another type', () {
      final result = arguments.string('wrongText');

      expect(result, isA<Failure<String>>());
      expect(result.errorOrNull?.code, 'invalid_argument:wrongText');
    });
  });

  group('ControlArguments.integer', () {
    test('returns the integer value', () {
      expect(arguments.integer('number').valueOrNull, 4);
    });

    test('returns the fallback when the value is missing', () {
      expect(arguments.integer('missing', fallback: 7).valueOrNull, 7);
    });

    test('fails when the value is missing and there is no fallback', () {
      final result = arguments.integer('missing');

      expect(result, isA<Failure<int>>());
      expect(result.errorOrNull?.code, 'invalid_argument:missing');
    });

    test('fails when the value has another type', () {
      final result = arguments.integer('wrongNumber');

      expect(result, isA<Failure<int>>());
      expect(result.errorOrNull?.code, 'invalid_argument:wrongNumber');
    });

    test('fails when the value is below the minimum', () {
      final result = arguments.integer('number', min: 5);

      expect(result, isA<Failure<int>>());
      expect(result.errorOrNull?.code, 'invalid_argument:number');
    });

    test('fails when the value is above the maximum', () {
      final result = arguments.integer('number', max: 3);

      expect(result, isA<Failure<int>>());
      expect(result.errorOrNull?.code, 'invalid_argument:number');
    });
  });

  group('ControlArguments.boolean', () {
    test('returns the boolean value', () {
      expect(arguments.boolean('flag').valueOrNull, isTrue);
    });

    test('returns the fallback when the value is missing', () {
      expect(arguments.boolean('missing').valueOrNull, isFalse);
      expect(arguments.boolean('missing', fallback: true).valueOrNull, isTrue);
    });

    test('fails when the value has another type', () {
      final result = arguments.boolean('wrongFlag');

      expect(result, isA<Failure<bool>>());
      expect(result.errorOrNull?.code, 'invalid_argument:wrongFlag');
    });
  });
}
