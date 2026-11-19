---
name: domain-usecases
description: "Casos de uso en application/domain, cubit delgado y presentación opcional: dónde vive la lógica y cómo se comparte con la control API. Carga al implementar o revisar una feature con lógica."
license: AGPL-3.0
---

# Dominio y casos de uso

## Cuándo cargar

Al implementar o revisar cualquier feature con lógica de negocio: al crear un
caso de uso, al detectar un cubit que orquesta, o al exponer una capacidad por
la control API. Carga `architecture` primero.

Contrato normativo: [`docs/domain/use-cases.md`](../../../docs/domain/use-cases.md).

## Capas

```mermaid
flowchart LR
  W[Componente Dd*] -->|BlocBuilder| C[Cubit]
  C -->|invoca| U[Caso de uso\ndomain/usecases]
  U -->|XxxInput -> XxxOutput| S[Servicio]
  U -->|XxxQuery -> Result T| R[Repositorio]
  S --> R
  R --> I[Integración]
  CAPI[IControlOperation\nNDJSON v1] -->|mismo UseCase| U
```

**Regla madre:** la lógica SIEMPRE vive en un caso de uso o en un servicio;
NUNCA en el cubit, el widget, la pantalla SDUI, la TUI ni el adaptador de la
control API.

- El engine es el daemon `dry_devil_control` + dominio. Flutter es presentation
  **opcional**: apagarla no reduce capacidades.
- presentation (Flutter) → application/domain (casos de uso) → services →
  repositories → integrations. Las dependencias apuntan hacia adentro.

## Caso de uso vs servicio

| | Caso de uso | Servicio |
|---|---|---|
| Qué representa | Una **intención del operador** (`RunNmapScan`, `StopHotspot`) | Una **operación técnica atómica** (`run`, `parse`, `read`) |
| Decide | Validación de dominio, secuencia, retry, timeout, cancelación, selección de herramienta/backend | Nada del flujo de negocio |
| Llama a | Servicios, repositorios | Repositorios u otro servicio |
| Contrato | `<Nombre>Input` → `<Nombre>Output` con `Success`/`Failed(AppError)` | `XxxInput` → `XxxOutput` con `XxxSuccess`/`XxxFailed(AppError)` |
| Conoce la UI | No | No |

Un caso de uso de una sola línea que solo reenvía al servicio es un envoltorio:
agrupá por intención, no por método.

## Ubicación y naming

```
lib/modules/<feature>/domain/usecases/<nombre>/
  i_<nombre>_use_case.dart      # abstract interface class I<Nombre>UseCase
  <nombre>_use_case.dart        # final class <Nombre>UseCase implements ...
  input_output/<nombre>/
    <nombre>_input.dart
    <nombre>_output.dart        # sealed + <Nombre>Success / <Nombre>Failed
```

- Interfaz `I<Nombre>UseCase`, implementación `<Nombre>UseCase`.
- Verbo en el nombre: `RunNmapScan`, `CancelNmapScan`, `LoadSettings`.
- Sin excepciones para control de flujo: todo fallo es `XxxFailed(AppError)`.
- Las entidades siguen en `entities/`; moverlas a `domain/entities/` es deuda
  abierta, no un hecho.

## Qué NO es un caso de uso

- Navegación entre pasos, paneles o pestañas; D-pad y foco.
- Animaciones, tema, colores, tamaño de texto.
- Formato de texto de pantalla (fechas, unidades, truncado de consola).
- Debounce o throttle puramente visual.
- Copys de confirmación/error: `AppError` se mapea a texto en presentation.
- Construcción de payloads SDUI o de líneas NDJSON.

## Cómo detectar un cubit contaminado

| Señal en el cubit | Qué se mueve |
|---|---|
| Construye `argv` o arma un comando | Caso de uso (el servicio ejecuta) |
| Parsea stdout/stderr, XML o JSON de herramienta | Servicio de parseo o caso de uso |
| Hace retry, timeout, backoff o espera de readiness | Caso de uso |
| Elige entre backends o herramientas | Caso de uso |
| Persiste o lee Hive directamente | Repositorio vía caso de uso |
| Decide entre caminos con `if (tool == …)` | Caso de uso |
| Mantiene un proceso vivo o un supervisor | Servicio (como `DosService`) |
| Importa `dart:io`, `integrations/` o `IProcessRunner` | Servicio/integración |

Cubit sano: campos de estado, `emit`, llamadas al caso de uso y mapeo
`Output → State`.

## Cómo detectar lógica en presentation (componentes y SDUI)

La misma señal vale para `components/` **y** para las pantallas SDUI en
`lib/modules/remote_ui/screens/`: una pantalla solo arma `UiScreen`/`UiAction` e
invoca casos de uso o `IControlOperation`; nunca ejecuta procesos ni I/O.

```bash
grep -rlE "IProcessRunner|Process\(|dart:io|Platform\." \
  lib/modules/*/components lib/modules/remote_ui/screens
grep -rn "services/" lib/modules/remote_ui/screens
```

Cualquier coincidencia fuera de un caso de uso o de un servicio es un hallazgo
que bloquea el cierre. El procedimiento completo de verificación es
[`docs/domain/use-cases.md`](../../../docs/domain/use-cases.md) §10; no se
duplica acá.

## Registro en IoC

Todo caso de uso se registra en **los dos** composition roots:

- `lib/infrastructure/ioc_manager.dart` (app con Flutter).
- `lib/infrastructure/remote_ui_composition.dart` (daemon sin Flutter).

Se resuelve por constructor injection, igual en el cubit que en la
`IControlOperation`. La operación de control no instancia servicios por su
cuenta.

## Consumo desde UI y desde la control API

```dart
// Cubit: solo invoca y mapea.
final output = await _runScan(RunNmapScanInput(target: target));
emit(switch (output) {
  RunNmapScanSuccess(:final result) => NmapLoaded(result),
  RunNmapScanFailed(:final error) => NmapFailed(error),
});
```

```dart
// Adaptador de transporte: mismo caso de uso, sin lógica.
final output = await useCase.execute(RunNmapScanInput(target: target));
```

El adaptador valida la forma del payload, llama al caso de uso y serializa el
resultado. No decide retry, herramienta ni secuencia.

## Paridad remota en el mismo paso

Cada `UiAction` o evento nuevo de una pantalla SDUI
(`lib/modules/remote_ui/screens/`) debe tener su `IControlOperation` en el
catálogo **en el mismo paso**. Si no se puede, se registra como deuda con ID
`P<n>` en [`docs/domain/presentation.md`](../../../docs/domain/presentation.md)
§6; sin ID no está documentada y el paso no cierra. Verificación:
[`docs/domain/use-cases.md`](../../../docs/domain/use-cases.md) §10.

## Ejemplo mínimo: antes / después

**Antes — cubit que orquesta** (mal):

```dart
class NmapCubit extends Cubit<NmapState> {
  Future<void> scan() async {
    final argv = ['-sV', '-p', ports, host];        // lógica
    final result = await _runner.run('nmap', argv); // integración
    if (result.exitCode != 0) { /* retry aquí */ }
    emit(NmapLoaded(_parseNmap(result.stdout)));    // parseo
  }
}
```

**Después — cubit que invoca un caso de uso** (bien):

```dart
class NmapCubit extends Cubit<NmapState> {
  NmapCubit({required IRunNmapScanUseCase useCase}) : _useCase = useCase,
      super(const NmapInitial());
  final IRunNmapScanUseCase _useCase;

  Future<void> scan() async {
    emit(const NmapLoading());
    final output = await _useCase.execute(RunNmapScanInput(target: _target));
    emit(switch (output) {
      RunNmapScanSuccess(:final scan) => NmapLoaded(scan),
      RunNmapScanFailed(:final error) => NmapFailed(error),
    });
  }
}
```

argv, retry y parseo se mudaron al caso de uso y a los servicios existentes.

## Estado actual (2026-11-17)

- `dos` ya delega en `DosService` + `DosProcessSupervisor` (extraído; falta
  mover el I/O a `domain/usecases/`).
- `nmap` tiene `INmapRunService` como precedente headless (parcial).
- El resto de los módulos todavía orquesta en el cubit: es deuda de migración,
  no una excepción permanente.

## Checklist de aceptación

- [ ] Existe `domain/usecases/<nombre>/` con interfaz e impl.
- [ ] El cubit no construye argv, no parsea salida, no hace retry ni elige
      herramienta; solo invoca el caso de uso y mapea `Output → State`.
- [ ] El caso de uso maneja secuencia, retry, timeout, cancelación y selección
      de herramienta; devuelve `Success`/`Failed(AppError)`.
- [ ] El servicio quedó atómico: no decide flujo de negocio.
- [ ] Sin `package:flutter`, `dart:ui`, `path_provider`, display ni estado de
      widgets en domain/services/repositories.
- [ ] Registrado en `ioc_manager.dart` y en `remote_ui_composition.dart`.
- [ ] Expuesto por una `IControlOperation` con el mismo input, o anotado como
      deuda de paridad con ID `P<n>` en `docs/domain/presentation.md` §6.
- [ ] Cada `UiAction`/evento nuevo de pantalla SDUI tiene operación en el
      catálogo en el mismo paso, o deuda con ID.
- [ ] Paridad verificada con el procedimiento de `docs/domain/use-cases.md` §10.
- [ ] El flujo quedó en `docs/features/<feature>/flow.md`.

Devuelve: `caso_de_uso`, `input`, `output`, `servicios`, `paridad_remota` y
`next_action`.
