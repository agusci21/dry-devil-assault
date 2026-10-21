import 'package:flutter_test/flutter_test.dart';

import 'package:dry_devil/integrations/injector/injector.dart';

class _Service {
  _Service(this.name);
  final String name;
}

void main() {
  group('Injector', () {
    late Injector injector;

    setUp(() {
      injector = Injector();
    });

    test('registerFactory creates a new instance each resolve', () {
      var counter = 0;
      injector.registerFactory<_Service>(() => _Service('f${counter++}'));
      final a = injector.resolve<_Service>();
      final b = injector.resolve<_Service>();
      expect(a, isNot(same(b)));
      expect(a.name, 'f0');
      expect(b.name, 'f1');
    });

    test('registerLazySingleton returns the same instance', () {
      injector.registerLazySingleton<_Service>(() => _Service('ls'));
      expect(injector.resolve<_Service>(), same(injector.resolve<_Service>()));
    });

    test('registerSingleton returns the provided instance', () {
      final instance = _Service('s');
      injector.registerSingleton<_Service>(instance);
      expect(injector.resolve<_Service>(), same(instance));
    });

    test('isRegistered reflects registration state', () {
      expect(injector.isRegistered<_Service>(), isFalse);
      injector.registerFactory<_Service>(() => _Service('x'));
      expect(injector.isRegistered<_Service>(), isTrue);
    });

    test('re-registering replaces the previous registration', () {
      injector.registerFactory<_Service>(() => _Service('first'));
      injector.registerFactory<_Service>(() => _Service('second'));
      expect(injector.resolve<_Service>().name, 'second');
    });

    test('re-registering a lazy singleton replaces it', () {
      injector.registerLazySingleton<_Service>(() => _Service('first'));
      injector.registerLazySingleton<_Service>(() => _Service('second'));
      expect(injector.resolve<_Service>().name, 'second');
    });

    test('re-registering a singleton replaces it', () {
      injector.registerSingleton<_Service>(_Service('first'));
      injector.registerSingleton<_Service>(_Service('second'));
      expect(injector.resolve<_Service>().name, 'second');
    });

    test('unregister removes the registration', () {
      injector.registerFactory<_Service>(() => _Service('x'));
      injector.unregister<_Service>();
      expect(injector.isRegistered<_Service>(), isFalse);
    });

    test('unregister of an unregistered type is a no-op', () {
      expect(() => injector.unregister<_Service>(), returnsNormally);
    });
  });
}
