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
- **Casos de uso**: se registran en **los dos** composition roots,
  `infrastructure/ioc_manager.dart` (app con Flutter) y
  `infrastructure/remote_ui_composition.dart` (daemon sin Flutter). Registrar en
  uno solo deja la feature inoperable en la UI o en el engine headless.
- **Cubit**: recibe el caso de uso por constructor. Nunca resuelve un servicio
  del locator para orquestar: si el cubit necesita un servicio para decidir, la
  lógica pertenece a un caso de uso.
- **`IControlOperation`**: recibe por constructor el **mismo** caso de uso que el
  cubit; no instancia servicios ni repositorios por su cuenta.
- El locator real es `get_it`, envuelto en `IInjector`/`Injector`
  (`integrations/injector/`). Los composition roots son
  `infrastructure/ioc_manager.dart` (app con Flutter) y
  `infrastructure/remote_ui_composition.dart` (daemon sin Flutter).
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
