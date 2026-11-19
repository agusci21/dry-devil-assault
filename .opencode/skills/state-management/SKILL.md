---
name: state-management
description: "Patrón Cubit + componente: sealed states, Equatable, constructor injection del caso de uso y cubit delgado. Carga al crear un componente o estado."
license: AGPL-3.0
---

# Gestión de estado (Cubit)

## Cuándo cargar

Al crear o revisar un componente (`StatefulWidget` con cubit) o su estado.

## Reglas duras

- Un **componente** es un `StatefulWidget` cuyo estado se deriva de un `Cubit`.
  Usa `flutter_bloc` (`BlocBuilder`/`BlocConsumer`), no `setState` para el
  estado de negocio.
- El `Cubit` recibe sus dependencias por **constructor** (el **caso de uso**),
  nunca resuelve el locator dentro de su lógica. Ejemplo:

  ```dart
  final class SystemInfoCubit extends Cubit<SystemInfoState> {
    SystemInfoCubit({required ILoadSystemSummaryUseCase loadSummary})
        : _loadSummary = loadSummary,
          super(const SystemInfoInitial());
    final ILoadSystemSummaryUseCase _loadSummary;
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
  usando un fake del **caso de uso** (ver `testing`). La regla de negocio se
  testea en el caso de uso, no dos veces en el cubit.

## Cubit delgado

El cubit es la última capa de presentation antes del dominio. **Solo**:

- guarda estado de presentación (`sealed class XxxState` + `Equatable`);
- invoca **casos de uso** por constructor injection;
- mapea `XxxOutput`/`XxxFailed(AppError)` al estado y emite.

**No puede**:

- construir `argv`, comandos ni payloads;
- parsear stdout/stderr, XML o JSON de una herramienta;
- hacer retry, timeout, backoff o espera de readiness;
- elegir binario, backend o herramienta;
- persistir ni leer Hive, archivos o configuración directamente;
- decidir entre caminos de negocio con `if (tool == …)`;
- importar `IProcessRunner`, `integrations/`, `dart:io` ni `path_provider`.

Anti-patrones frecuentes: `Process.run` en el cubit, `Duration` de reintento
propio, `String.split` de la salida de Nmap, `Box<…>` de Hive y un `switch` que
elige entre hping3 y nping. Cada uno se mueve a un caso de uso o servicio (ver
`domain-usecases` y
[`docs/domain/use-cases.md`](../../../docs/domain/use-cases.md) §7).

Mapeo típico:

```dart
Future<void> run() async {
  emit(const NmapRunning());
  final output = await _useCase.execute(RunNmapScanInput(target: target));
  emit(switch (output) {
    RunNmapScanSuccess(:final scan) => NmapLoaded(scan),
    RunNmapScanFailed(:final error) => NmapFailed(error),
  });
}
```

El widget solo refleja el estado y muestra el `AppError` ya mapeado; no vuelve a
validar rangos ni formatos (`docs/domain/presentation.md`).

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
