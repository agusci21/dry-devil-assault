import 'package:dry_devil/integrations/injector/i_injector.dart';
import 'package:get_it/get_it.dart' hide FactoryFunc;

/// `IInjector` implementation backed by `get_it`.
final class Injector implements IInjector {
  Injector({GetIt? getIt}) : _getIt = getIt ?? GetIt.asNewInstance();

  final GetIt _getIt;

  @override
  void registerFactory<T extends Object>(FactoryFunc<T> factoryFunc) {
    if (_getIt.isRegistered<T>()) {
      _getIt.unregister<T>();
    }
    _getIt.registerFactory<T>(factoryFunc);
  }

  @override
  void registerLazySingleton<T extends Object>(FactoryFunc<T> factoryFunc) {
    if (_getIt.isRegistered<T>()) {
      _getIt.unregister<T>();
    }
    _getIt.registerLazySingleton<T>(factoryFunc);
  }

  @override
  void registerSingleton<T extends Object>(T instance) {
    if (_getIt.isRegistered<T>()) {
      _getIt.unregister<T>();
    }
    _getIt.registerSingleton<T>(instance);
  }

  @override
  T resolve<T extends Object>() => _getIt.get<T>();

  @override
  bool isRegistered<T extends Object>() => _getIt.isRegistered<T>();

  @override
  void unregister<T extends Object>() {
    if (_getIt.isRegistered<T>()) {
      _getIt.unregister<T>();
    }
  }
}
