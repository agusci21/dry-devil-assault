---
name: state-management
description: "Patrón Cubit + componente: sealed states, Equatable, constructor injection del servicio. Carga al crear un componente o estado."
license: AGPL-3.0
---

# Gestión de estado (Cubit)

## Cuándo cargar

Al crear o revisar un componente (`StatefulWidget` con cubit) o su estado.

## Reglas duras

- Un **componente** es un `StatefulWidget` cuyo estado se deriva de un `Cubit`.
  Usa `flutter_bloc` (`BlocBuilder`/`BlocConsumer`), no `setState` para el
  estado de negocio.
- El `Cubit` recibe sus dependencias por **constructor** (p. ej. el servicio),
  nunca resuelve el locator dentro de su lógica. Ejemplo:

  ```dart
  final class SystemInfoCubit extends Cubit<SystemInfoState> {
    SystemInfoCubit({required ISystemInfoService service})
        : _service = service,
          super(const SystemInfoInitial());
    final ISystemInfoService _service;
    Future<void> load() async { /* emite Loading/Loaded/Failed */ }
  }
  ```

- El **estado** es una `sealed class XxxState extends Equatable` con variantes
  `Initial`/`Loading`/`Loaded`/`Failed` (o un estado inmutable + `copyWith` para
  UI síncrona simple). Implementa `props` y testea la igualdad.
- El componente declara `final XxxCubit? cubit;` y en el `State` hace
  `late final _cubit = widget.cubit ?? IoCManager.get<XxxCubit>();`.
- Dispara efectos secundarios (load) en `initState` vía
  `WidgetsBinding.instance.addPostFrameCallback`, con guarda `if (mounted)`.
  No llames a `emit` durante `build`.
- Cubre el cubit con tests: estado inicial, transición a `Loaded` y a `Failed`,
  usando un fake del servicio (ver `testing`).

## Diagrama

```mermaid
stateDiagram-v2
  [*] --> Initial
  Initial --> Loading: load()
  Loading --> Loaded: XxxSuccess
  Loading --> Failed: XxxFailed
  Failed --> Loading: retry/load()
```

Devuelve: `componente`, `estados`, `dependencias` y `next_action`.
