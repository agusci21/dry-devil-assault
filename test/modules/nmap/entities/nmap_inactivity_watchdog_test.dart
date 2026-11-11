import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/modules/nmap/entities/nmap_inactivity_watchdog.dart';

void main() {
  group('NmapInactivityWatchdog', () {
    test('fires once after the timeout without activity', () async {
      var calls = 0;
      final watchdog = NmapInactivityWatchdog(
        timeout: const Duration(milliseconds: 40),
        onStall: () => calls++,
      );

      watchdog.arm();
      expect(watchdog.isArmed, isTrue);

      await Future<void>.delayed(const Duration(milliseconds: 100));

      expect(calls, 1);
      expect(watchdog.isArmed, isFalse);
      watchdog.cancel();
    });

    test('does not fire while touch keeps resetting the countdown', () async {
      var calls = 0;
      final watchdog = NmapInactivityWatchdog(
        timeout: const Duration(milliseconds: 40),
        onStall: () => calls++,
      );

      watchdog.arm();
      final ticker = Timer.periodic(
        const Duration(milliseconds: 20),
        (_) => watchdog.touch(),
      );

      await Future<void>.delayed(const Duration(milliseconds: 120));
      ticker.cancel();

      expect(calls, 0);
      expect(watchdog.isArmed, isTrue);
      watchdog.cancel();
    });

    test('cancel before the deadline prevents the stall', () async {
      var calls = 0;
      final watchdog = NmapInactivityWatchdog(
        timeout: const Duration(milliseconds: 40),
        onStall: () => calls++,
      );

      watchdog.arm();
      await Future<void>.delayed(const Duration(milliseconds: 10));
      watchdog.cancel();

      await Future<void>.delayed(const Duration(milliseconds: 80));

      expect(calls, 0);
      expect(watchdog.isArmed, isFalse);
    });

    test('a zero timeout disables the watchdog', () async {
      var calls = 0;
      final watchdog = NmapInactivityWatchdog(
        timeout: Duration.zero,
        onStall: () => calls++,
      );

      watchdog.arm();
      expect(watchdog.isArmed, isFalse);

      await Future<void>.delayed(const Duration(milliseconds: 50));

      expect(calls, 0);
      expect(watchdog.isArmed, isFalse);
    });
  });
}
