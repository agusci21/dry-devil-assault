import 'dart:math';

import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/modules/bettercap/entities/bettercap_run_id.dart';

void main() {
  group('BettercapRunId', () {
    test('usa el formato yyyyMMdd-HHmmss-4hex con reloj fijo', () {
      final id = BettercapRunId.generate(
        now: DateTime(2026, 10, 30, 14, 5, 9),
        random: _FixedRandom(0xABCD),
      );
      expect(id, '20261030-140509-abcd');
      expect(BettercapRunId.isValid(id), isTrue);
    });

    test('rellena mes, día, hora y sufijo con ceros', () {
      final id = BettercapRunId.generate(
        now: DateTime(2026, 1, 2, 3, 4, 5),
        random: _FixedRandom(0x00FF),
      );
      expect(id, '20260102-030405-00ff');
    });

    test('convierte el reloj a hora local', () {
      final utc = DateTime.utc(2026, 10, 30, 12, 5, 9);
      final id = BettercapRunId.generate(now: utc, random: _FixedRandom(1));
      final local = utc.toLocal();
      final expected =
          '${local.year.toString().padLeft(4, '0')}'
          '${local.month.toString().padLeft(2, '0')}'
          '${local.day.toString().padLeft(2, '0')}-'
          '${local.hour.toString().padLeft(2, '0')}'
          '${local.minute.toString().padLeft(2, '0')}'
          '${local.second.toString().padLeft(2, '0')}-0001';
      expect(id, expected);
    });

    test('sin inyecciones genera un id válido', () {
      expect(BettercapRunId.isValid(BettercapRunId.generate()), isTrue);
    });

    test('rechaza formatos inválidos', () {
      expect(BettercapRunId.isValid('20261030-140509-ABCD'), isFalse);
      expect(BettercapRunId.isValid('20261030-140509-abcd '), isFalse);
      expect(BettercapRunId.isValid('run_20261030-140509-abcd'), isFalse);
      expect(BettercapRunId.isValid(''), isFalse);
    });
  });
}

final class _FixedRandom implements Random {
  _FixedRandom(this._value);

  final int _value;

  @override
  int nextInt(int max) => _value % max;

  @override
  double nextDouble() => 0;

  @override
  bool nextBool() => false;
}
