import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/integrations/app_shutdown/app_shutdown_coordinator.dart';

void main() {
  group('AppShutdownCoordinator', () {
    test('ejecuta en orden LIFO y captura los errores', () async {
      final coordinator = AppShutdownCoordinator();
      final calls = <String>[];
      Future<void> first() async => calls.add('first');
      Future<void> second() async {
        calls.add('second');
        throw StateError('segundo roto');
      }

      Future<void> third() async => calls.add('third');
      coordinator.register(first);
      coordinator.register(second);
      coordinator.register(third);

      await coordinator.run();

      expect(calls, ['third', 'second', 'first']);
      expect(coordinator.errors, hasLength(1));
      expect(coordinator.errors.single, isA<StateError>());
    });

    test('aplica timeout por callback y sigue con el resto', () async {
      final coordinator = AppShutdownCoordinator(
        timeout: const Duration(milliseconds: 10),
      );
      final calls = <String>[];
      Future<void> hangs() => Completer<void>().future;
      coordinator.register(() async => calls.add('después'));
      coordinator.register(hangs);

      await coordinator.run().timeout(const Duration(seconds: 1));

      expect(calls, ['después']);
      expect(coordinator.errors.single, isA<TimeoutException>());
    });

    test('run es idempotente mientras está en curso', () async {
      final coordinator = AppShutdownCoordinator();
      final gate = Completer<void>();
      var calls = 0;
      coordinator.register(() async {
        calls += 1;
        await gate.future;
      });

      final first = coordinator.run();
      final second = coordinator.run();

      expect(identical(first, second), isTrue);
      gate.complete();
      await first;
      await coordinator.run();

      expect(calls, 1);
    });

    test('unregister quita el callback y es no-op si no existe', () async {
      final coordinator = AppShutdownCoordinator();
      final calls = <String>[];
      Future<void> removed() async => calls.add('removed');
      Future<void> kept() async => calls.add('kept');
      coordinator.register(removed);
      coordinator.register(kept);

      coordinator.unregister(removed);
      coordinator.unregister(removed);

      await coordinator.run();

      expect(calls, ['kept']);
    });

    test('register después de run se ignora', () async {
      final coordinator = AppShutdownCoordinator();
      var calls = 0;
      coordinator.register(() async => calls += 1);
      await coordinator.run();

      coordinator.register(() async => calls += 1);
      await coordinator.run();

      expect(calls, 1);
    });

    test('errors es una vista inmutable vacía antes de ejecutar', () {
      final coordinator = AppShutdownCoordinator();

      expect(coordinator.errors, isEmpty);
      expect(
        () => coordinator.errors.add(StateError('no')),
        throwsUnsupportedError,
      );
    });
  });
}
