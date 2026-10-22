import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/formatters/format.dart';

void main() {
  group('Format.temperature', () {
    test('null renders an em dash', () {
      expect(Format.temperature(null), '\u2014');
    });

    test('formats with one decimal', () {
      expect(Format.temperature(45.678), '45.7 \u00B0C');
    });
  });

  group('Format.bytes', () {
    test('zero renders 0 B', () => expect(Format.bytes(0), '0 B'));
    test('negative renders 0 B', () => expect(Format.bytes(-5), '0 B'));
    test(
      'bytes range has no decimals',
      () => expect(Format.bytes(512), '512 B'),
    );
    test('kibibytes range', () => expect(Format.bytes(2048), '2.0 KB'));
    test('gibibytes range', () {
      expect(Format.bytes(3 * 1024 * 1024 * 1024), '3.0 GB');
    });
    test('tebibytes range', () {
      expect(Format.bytes(5 * 1024 * 1024 * 1024 * 1024), '5.0 TB');
    });
  });

  group('Format.load', () {
    test('rounds to two decimals', () {
      expect(Format.load(1.23456), '1.23');
    });
  });

  group('Format.uptime', () {
    test('negative renders 0s', () => expect(Format.uptime(-1), '0s'));
    test('zero renders 0s', () => expect(Format.uptime(0), '0s'));
    test('seconds only', () => expect(Format.uptime(45), '45s'));
    test('minutes and seconds', () => expect(Format.uptime(90), '1m 30s'));
    test('hours minutes seconds', () {
      expect(Format.uptime(3661), '1h 1m 1s');
    });
    test('days hours minutes seconds', () {
      expect(Format.uptime(90061), '1d 1h 1m 1s');
    });
  });

  group('Format.percent', () {
    test('converts ratio to whole percent', () {
      expect(Format.percent(0.5), '50%');
    });
  });

  group('Format.ipList', () {
    test('empty list renders an em dash', () {
      expect(Format.ipList(const []), '\u2014');
    });
    test('joins addresses with a comma', () {
      expect(Format.ipList(const ['1.1.1.1', '2.2.2.2']), '1.1.1.1, 2.2.2.2');
    });
  });

  group('Format.dateTime', () {
    test('null renders an em dash', () {
      expect(Format.dateTime(null), '\u2014');
    });
    test('formats a local date with padded parts', () {
      final local = DateTime(2026, 1, 2, 3, 4, 5);
      expect(Format.dateTime(local), '2026-01-02 03:04:05');
    });
  });
}
