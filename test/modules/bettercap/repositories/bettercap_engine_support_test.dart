import 'dart:async';

import 'package:dry_devil/modules/bettercap/repositories/bettercap_engine/bettercap_engine_support.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('defaultBettercapClock devuelve la hora de pared', () {
    final before = DateTime.now();
    final now = defaultBettercapClock();
    final after = DateTime.now();

    expect(now.isBefore(before), isFalse);
    expect(now.isAfter(after), isFalse);
  });

  test('defaultBettercapDelay completa sin lanzar', () async {
    await defaultBettercapDelay(Duration.zero);
  });

  test('defaultBettercapTimer dispara y refleja isActive', () async {
    final fired = Completer<void>();
    final timer = defaultBettercapTimer(
      const Duration(milliseconds: 1),
      fired.complete,
    );

    expect(timer.isActive, isTrue);
    await fired.future;
    expect(timer.isActive, isFalse);

    // `cancel` es idempotente.
    timer.cancel();
  });

  test('parsea y compara versiones semánticas', () {
    expect(parseBettercapVersion('bettercap 2.32.1'), '2.32.1');
    expect(parseBettercapVersion('sin versión'), isNull);
    expect(compareBettercapVersions('2.31.0', '2.30.9'), greaterThan(0));
    expect(compareBettercapVersions('2.30.0', '2.30.0'), 0);
    expect(compareBettercapVersions('mal', '2.30.0'), 0);
    expect(isBettercapVersionAtLeast('2.30.0', '2.30.0'), isTrue);
    expect(isBettercapVersionAtLeast('sin versión', '2.30.0'), isFalse);
  });
}
