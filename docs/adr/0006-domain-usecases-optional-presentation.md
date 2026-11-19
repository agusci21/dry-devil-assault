# ADR 0006 — Casos de uso en dominio y presentación opcional

- **Estado**: Aceptado.
- **Fecha**: 2026-11-17.
- **Contexto**: separación de la lógica de negocio respecto de Flutter y
  paridad de capacidades entre la UI local y el daemon.
- **Relacionados**: [`../domain/use-cases.md`](../domain/use-cases.md),
  [`../domain/presentation.md`](../domain/presentation.md),
  [`../architecture.md`](../architecture.md),
  [`../technical-debt/compilation.md`](../technical-debt/compilation.md) y
  [ADR 0002](0002-rendering-gtk-kiosk.md) (GTK/Linux).

## Contexto

Hoy la cadena es `componente → cubit → servicio → repositorio → integración`.
De los 19 cubits del proyecto, solo Nmap tiene un run-service headless
(`INmapRunService`) y DoS ya delega en `DosService` + `DosProcessSupervisor`; el
resto orquesta en el cubit. Eso produce tres problemas concretos:

1. **Lógica atrapada en la UI.** argv, parseo, retry y selección de backend
   viven en cubits. Si la UI no se monta, la capacidad no existe.
2. **Paridad incompleta.** El catálogo de la control API expone solo `nmap`,
   `dos`, `field` y `system`. Todo lo demás no se puede operar sin Flutter, y el
   objetivo es que la app sea usable como daemon.
3. **Riesgo de duplicación.** Al agregar un camino remoto, la tentación es
   reimplementar validaciones y secuencias en el adaptador de la control API.

El contexto de despliegue agrava el punto 2: Flutter no tiene cross-compile
(`flutter_tools` corta arm64 con un `throwToolExit`), mientras el daemon sí se
compila cruzado con `dart compile exe --target-arch=arm64`. Un engine headless
completo es el camino para construir y distribuir sin QEMU para el daemon y para
operar equipos sin pantalla.

## Decisión

Se adopta una capa de **casos de uso** en `application/domain` y se declara la
presentación Flutter **opcional**.

1. Cuatro capas: presentation (Flutter) → application/domain (casos de uso en
   `domain/usecases/`) → services → repositories → integrations.
2. La lógica de negocio vive en un caso de uso o en un servicio, nunca en un
   cubit, widget, pantalla SDUI, cliente TUI ni adaptador de la control API.
3. El caso de uso representa **una intención del operador** y maneja secuencia,
   retry, timeout, cancelación y selección de herramienta. Input/Output
   tipados; los fallos son `XxxFailed(AppError)`, no excepciones.
4. El servicio queda como operación técnica atómica sobre una fuente y no
   decide flujo ni secuencia.
5. El cubit solo guarda estado de presentación, invoca casos de uso y mapea
   resultados.
6. El engine es el daemon + dominio. Apagar la UI no reduce capacidades.
7. Todo caso de uso se registra en `ioc_manager.dart` y en
   `remote_ui_composition.dart`, y se consume igual desde el cubit y desde una
   `IControlOperation` (NDJSON v1).
8. Prohibido en domain/services/repositories: `package:flutter`, `dart:ui`,
   `path_provider`, display y estado de widgets.
9. Layout `lib/modules/<feature>/domain/usecases/<nombre>/`; interfaz
   `I<Nombre>UseCase`; I/O `<Nombre>Input`/`<Nombre>Output` con
   `<Nombre>Success`/`<Nombre>Failed(AppError)`. Las entidades siguen en
   `entities/`; su mudanza a `domain/entities/` queda como deuda explícita.

La migración es incremental por feature: extraer, registrar, consumir desde el
cubit y exponer la operación remota en el mismo paso. Hasta que la operación
exista en el catálogo, la feature es deuda de paridad.

## Alternativas descartadas

| Alternativa | Por qué se descarta |
|---|---|
| **Dejar la lógica en los cubits** | La capacidad queda atada a Flutter: no hay daemon, no hay TUI, no hay paridad remota. Contradice la visión de app única con UI opcional. |
| **Daemon en otro lenguaje (Go/Rust/Python)** | Duplica modelos, errores y protocolo; exige mantener dos implementaciones de cada feature y no reutiliza servicios ni repositorios existentes. |
| **UI obligatoria y control remoto por espejo de pantalla** | Consume CPU y memoria en la Pi Zero 2 W, mantiene la lógica en la UI y no permite operación por SSH ni por scripts. |
| **Big-bang de los 19 módulos** | Riesgo alto y sin valor incremental: se migra feature por feature con comportamiento equivalente. |
| **Caso de uso por método de servicio** | Genera un caso de uso por llamada técnica y diluye la regla de negocio; el caso de uso debe ser una intención, no un envoltorio. |

## Consecuencias

**Positivas**

- La misma capacidad se ejecuta desde la UI, SDUI, BT, HTTP/WS y la TUI sin
  reimplementar lógica.
- Los casos de uso se testean sin Flutter ni display.
- El daemon puede compilarse cruzado y distribuirse sin el bundle Flutter.
- La migración es verificable: un cubit sano no importa `dart:io` ni
  `integrations/`.

**Negativas / riesgos**

- Deuda de migración visible: salvo `nmap` (parcial) y `dos` (extraído), el
  resto sigue orquestando en el cubit.
- Riesgo de casos de uso «de una línea» que solo reenvían al servicio;
  se corrige agrupando por intención, no por método.
- El catálogo incompleto de la control API hace que «solo daemon» todavía no
  sea operable de punta a punta (deuda D6 de compilación).
- Doble registro (`ioc_manager.dart` y `remote_ui_composition.dart`) suma
  mantenimiento si se olvida uno; es requisito de aceptación (R10).

## Alcance excluido

Esta decisión no mueve entidades a `domain/entities/`, no cambia el pipeline de
build, no implementa la TUI ni amplía el catálogo de la control API. Eso queda
como deuda en [`use-cases.md`](../domain/use-cases.md) y
[`compilation.md`](../technical-debt/compilation.md).
