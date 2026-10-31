import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/modules/bettercap/components/bettercap_panel/bettercap_ticker.dart';

import 'bettercap_cubit_test_fakes.dart';

void main() {
  group('BettercapTicker', () {
    test('start emits clock ticks through the injected timer', () async {
      final timers = FakeBettercapTimers();
      final now = DateTime(2026, 10, 30, 12);
      final ticker = BettercapTicker(
        clock: () => now,
        timerFactory: timers.call,
      );
      final received = <DateTime>[];
      final subscription = ticker.ticks.listen(received.add);
      addTearDown(subscription.cancel);
      addTearDown(ticker.dispose);

      ticker.start();
      ticker.start();

      expect(timers.created.length, 1);
      expect(timers.created.single.duration, const Duration(seconds: 1));
      expect(ticker.isRunning, isTrue);

      timers.fireFor(const Duration(seconds: 1));
      await pumpEventQueue();

      expect(received, [now]);
    });

    test('stop cancels the timer and keeps the stream open', () async {
      final timers = FakeBettercapTimers();
      final ticker = BettercapTicker(timerFactory: timers.call);
      final received = <DateTime>[];
      final subscription = ticker.ticks.listen(received.add);
      addTearDown(subscription.cancel);
      addTearDown(ticker.dispose);

      ticker.start();
      timers.fireFor(const Duration(seconds: 1));
      await pumpEventQueue();
      expect(received.length, 1);

      ticker.stop();
      ticker.stop();

      expect(ticker.isRunning, isFalse);
      timers.fireFor(const Duration(seconds: 1));
      await pumpEventQueue();
      expect(received.length, 1);

      // El stream sigue abierto: un nuevo start vuelve a emitir.
      ticker.start();
      timers.fireFor(const Duration(seconds: 1));
      await pumpEventQueue();
      expect(received.length, 2);
    });

    test(
      'dispose is idempotent, closes the stream and blocks restarts',
      () async {
        final timers = FakeBettercapTimers();
        final ticker = BettercapTicker(timerFactory: timers.call);
        final received = <DateTime>[];
        ticker.ticks.listen(received.add);

        ticker.start();
        await ticker.dispose();
        await ticker.dispose();

        expect(ticker.isRunning, isFalse);
        expect(timers.created.single.isActive, isFalse);

        ticker.start();
        expect(timers.created.length, 1);
        timers.fireFor(const Duration(seconds: 1));
        await pumpEventQueue();
        expect(received, isEmpty);
      },
    );
  });
}
