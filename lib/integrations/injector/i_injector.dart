/// Factory used to construct a registered dependency.
typedef FactoryFunc<T> = T Function();

/// Minimal service-locator contract.
///
/// Implemented by `Injector` (wrapping `get_it`). Keeping this as an
/// abstraction lets tests and alternate compositions register their own
/// fakes without touching the concrete locator.
abstract class IInjector {
  void registerFactory<T extends Object>(FactoryFunc<T> factoryFunc);

  void registerLazySingleton<T extends Object>(FactoryFunc<T> factoryFunc);

  void registerSingleton<T extends Object>(T instance);

  T resolve<T extends Object>();

  bool isRegistered<T extends Object>();

  void unregister<T extends Object>();
}
