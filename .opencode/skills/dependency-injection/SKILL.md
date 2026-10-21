---
name: dependency-injection
description: "Inyección de dependencias con get_it vía IInjector/Injector y IoCManager. Carga al registrar o cambiar dependencias."
license: AGPL-3.0
---

# Inyección de dependencias (get_it)

## Cuándo cargar

Al añadir o cambiar un registro en `ioc_manager.dart` o una dependencia de
constructor.

## Reglas duras

- **Constructor injection** con tokens de abstracción (`ISystemInfoService`,
  `ISystemInfoRepository`, `IProcessRunner`, …). Los cubits/servicios reciben
  sus dependencias por constructor; no resuelven el locator en su lógica.
- El locator real es `get_it`, envuelto en `IInjector`/`Injector`
  (`integrations/injector/`). El composition root único es
  `infrastructure/ioc_manager.dart`.
- Registro por ciclo de vida:
  - `registerLazySingleton` para servicios/repositorios/integraciones sin estado.
  - `registerFactory` para cubits (estado por componente).
  - `registerSingleton` para instancias ya construidas.
- Resuelve dependencias dentro del factory con `i.resolve<…>()`:

  ```dart
  i
    ..registerLazySingleton<IProcessRunner>(ProcessRunner.new)
    ..registerLazySingleton<ISystemInfoSource>(
      () => SystemInfoSource(processRunner: i.resolve<IProcessRunner>()),
    )
    ..registerFactory<SystemInfoCubit>(
      () => SystemInfoCubit(service: i.resolve<ISystemInfoService>()),
    );
  ```

- `IoCManager.get<T>()` lanza `StateError` si no se ha llamado a
  `registerDependencies()`. `IoCManager.reset()` limpia el registro (tests).
- Los tests pueden pasar su propio `Injector()` a
  `registerDependencies(injector: …)` y re-registrar fakes (el wrapper
  reemplaza registros previos).

Devuelve: `token`, `implementación`, `ciclo_de_vida`, `owner` y `next_action`.
