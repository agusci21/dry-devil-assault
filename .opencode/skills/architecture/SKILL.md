---
name: architecture
description: "Capas y límites de Dry Devil: componente ⇄ cubit ⇄ caso de uso ⇄ servicio ⇄ repositorio ⇄ integración. Carga antes de crear o revisar cualquier módulo."
license: AGPL-3.0
---

# Arquitectura y límites

## Cuándo cargar

Siempre que se cree o revise un módulo, componente, cubit, servicio,
repositorio o integración.

## Diagrama genérico

```mermaid
flowchart LR
  W[Componente\nStatefulWidget] -->|BlocBuilder| C[Cubit\nXxxState]
  C -->|invoca, inyectado| U[Caso de uso\ndomain/usecases]
  U -->|XxxInput -> XxxOutput| S[Servicio\nIXxxService]
  S -->|XxxInput -> XxxOutput| R[Repositorio\nIXxxRepository]
  R -->|XxxQuery -> Result T| I[Integración\nProcess/Hive/Source]
  I -->|dart:io, /proc, Hive| OS[Sistema operativo]
  CAPI[IControlOperation] -->|mismo UseCase| U
```

## Reglas duras

- **Agnóstico al hardware**: la app debe funcionar en cualquier Linux de
  escritorio. La Pi Zero 2 W + LCD 3.5" es la referencia física, no un
  requisito. No hardcodees usuario, rutas, interfaz de red, resolución ni
  hardware; detectá o hacé configurable. Toda feature debe poder probarse en el
  portátil.
- **Una app, no modos**: no agregues “modo campo” ni un toggle de “modo kiosco”.
  El fullscreen es presentación automática según el monitor (≤ 480x320). Las
  opciones (autostart, headless, pantalla, remoto) son toggles independientes.
- **UI-first y paridad remota**: la UI local debe poder ejecutar todo; el mismo
  feature debe exponerse por SDUI/BT/web cuando el transporte esté disponible.
  Un servicio no depende de la UI para funcionar, pero la UI no puede quedar
  incompleta respecto del remoto.

- Un módulo vive en `lib/modules/<feature>/` y agrupa `components/`, `domain/`
  (`usecases/`), `services/`, `repositories/` y `entities/`. No pongas lógica de
  un feature en `core/` salvo que sea genuinamente compartida.
- **Caso de uso entre cubit y servicio**: la lógica de negocio vive en
  `lib/modules/<feature>/domain/usecases/<nombre>/` o en un servicio; nunca en
  el cubit, el widget, la pantalla SDUI, la TUI ni el adaptador de la control
  API. El caso de uso es una intención del operador (secuencia, retry, timeout,
  cancelación, selección de herramienta); el servicio es una operación técnica
  atómica. Detalle y naming en `domain-usecases` y
  [`docs/domain/use-cases.md`](../../../docs/domain/use-cases.md).
- **Dependencias hacia adentro**: la UI depende del cubit, el cubit del caso de
  uso, el caso de uso del servicio o del repositorio, el servicio del
  repositorio o de otro servicio, el repositorio de la integración. Nunca al
  revés. Un servicio no conoce la UI; un repositorio no conoce el cubit.
- **Prohibido en domain/use cases/services/repositories**: `package:flutter`,
  `dart:ui`, `path_provider`, display o estado de widgets. El daemon compila sin
  Flutter y la UI es presentation opcional.
- **DTO/entidad**: la integración devuelve datos crudos (`XxxRaw`); el
  repositorio los mapea a la entidad de dominio. No filtres el tipo crudo a las
  capas superiores.
- **Límites por abstracción**: cada dependencia externa se inyecta por su
  contrato (`IProcessRunner`, `ISystemInfoSource`, interfaces de repositorio).
  Nunca instancies `Process`/`Hive`/`File` dentro de un servicio o cubit.
- Hay **dos composition roots** y son los únicos que registran dependencias:
  `lib/infrastructure/ioc_manager.dart` (app Flutter) y
  `lib/infrastructure/remote_ui_composition.dart` (daemon/headless, sin
  Flutter). Un caso de uso se registra en **ambos**; no hay un tercer root.
- Consulta `lib/core/` para `errors/`, `result/`, `query/`, `entities/` y
  `widgets/` antes de crear duplicados.

## Decisiones

| Situación | Acción |
|---|---|
| Feature nueva | Aplica el patrón de módulo y las capas. |
| Duda de límite | El objeto de nivel inferior no debe importar al superior. |
| Datos crudos en dominio | Detén y mueve el mapeo al repositorio. |

Devuelve: `capa_afectada`, `límites`, `dependencias` y `next_action`.
