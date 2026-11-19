import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/core/formatters/relative_time.dart';

void main() {
  final now = DateTime.utc(2026, 1, 1, 12);

  group('relative', () {
    test('menos de un minuto y futuro son ahora', () {
      expect(
        relative(now.subtract(const Duration(seconds: 59)), now: now),
        'ahora',
      );
      expect(
        relative(now.add(const Duration(minutes: 5)), now: now),
        'ahora',
      );
    });

    test('minutos, horas y días', () {
      expect(
        relative(now.subtract(const Duration(minutes: 2)), now: now),
        'hace 2 min',
      );
      expect(
        relative(now.subtract(const Duration(minutes: 60)), now: now),
        'hace 1 h',
      );
      expect(
        relative(now.subtract(const Duration(hours: 23)), now: now),
        'hace 23 h',
      );
      expect(
        relative(now.subtract(const Duration(days: 3)), now: now),
        'hace 3 d',
      );
    });
  });
}
