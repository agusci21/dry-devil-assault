# Arquitectura de Dry Devil

Documento de referencia. El contrato normativo está en `AGENTS.md`; este
documento detalla la arquitectura con diagramas.

## 1. Cadena genérica de responsabilidades

Toda feature sigue la misma cadena. Es el **diagrama genérico** que cualquier
modelo debe aplicar para implementar un módulo:

```mermaid
flowchart LR
  subgraph UI["Presentación"]
    C[Componente<br/>StatefulWidget]
    CU[Cubit<br/>XxxState]
  end
  subgraph DOM["Dominio / aplicación"]
    S[Servicio<br/>IXxxService]
    R[Repositorio<br/>IXxxRepository]
  end
  subgraph INFRA["Infraestructura"]
    I[Integración<br/>IProcessRunner / Hive / Source]
  end

  C -->|BlocBuilder / BlocConsumer| CU
  CU -->|constructor injection| S
  S -->|XxxInput → XxxOutput| R
  R -->|XxxQuery → Result&lt;T&gt;| I
  I --> OS[Sistema operativo / Hive]
```

Reglas de la cadena:

1. Cada flecha es una dependencia de código que apunta **hacia abajo**.
2. La capa superior depende de una **abstracción** de la inferior, no de la
   implementación.
3. Los datos crudos se mapean a entidades de dominio en el repositorio.

## 2. Ejemplo concreto (feature `home`)

```mermaid
flowchart LR
  Panel[SystemInfoPanel<br/>componente] -->|BlocBuilder| Cubit[SystemInfoCubit]
  Cubit -->|ISystemInfoService| Svc[SystemInfoService]
  Svc -->|ISystemInfoRepository| Repo[SystemInfoRepository]
  Repo -->|ISystemInfoSource| Src[SystemInfoSource]
  Src -->|IProcessRunner| Proc[ProcessRunner]
  Proc --> OS[/proc, /sys, hostname/]
```

- `SystemInfoCubit.load()` → `SystemInfoService.getSystemInfo(GetSystemInfoInput)`.
- `SystemInfoService` → `SystemInfoRepository.getSystemInfo(GetSystemInfoQuery)` → `Result<SystemInfo>`.
- `SystemInfoRepository` mapea `SystemInfoRaw` (integración) → `SystemInfo` (entidad).
- `SystemInfoSource` lee `/proc`, `/sys`, `uname`, `hostname` vía `ProcessRunner`.

## 3. Capas y directorios

| Directorio | Responsabilidad | Ejemplo |
|---|---|---|
| `core/widgets/` | design system genérico | `DdButton`, `DdText`, `DdRadialMenu` |
| `core/errors/` | errores normalizados | `AppError` |
| `core/result/` | resultado de operación | `Result<T>` |
| `core/query/` | queries/comandos de repositorio | `FindAllQuery<T>` |
| `core/entities/` | entidades compartidas | `SystemInfo` |
| `integrations/` | límites de I/O | `ProcessRunner`, `HiveBootstrap` |
| `modules/<feature>/components/` | UI + cubit | `SystemInfoPanel` |
| `modules/<feature>/services/` | casos de uso | `SystemInfoService` |
| `modules/<feature>/repositories/` | acceso a datos | `SystemInfoRepository` |
| `infrastructure/` | composition root | `IoCManager` |

## 4. Inyección de dependencias

`get_it` envuelto en `IInjector`/`Injector`. Registro único en `IoCManager`:

```mermaid
flowchart TD
  IOC[IoCManager.registerDependencies]
  IOC --> PR[IProcessRunner → ProcessRunner]
  IOC --> SRC[ISystemInfoSource → SystemInfoSource]
  IOC --> REPO[ISystemInfoRepository → SystemInfoRepository]
  IOC --> SVC[ISystemInfoService → SystemInfoService]
  IOC --> CUB[SystemInfoCubit → factory]
  IOC --> SHELL[AppShellCubit → factory]
```

## 5. Errores

```mermaid
flowchart TD
  E[AppError] --> N[NotFound]
  E --> IO[InvalidOperation]
  E --> CE[CouldNotExecute]
  E --> G[GenericError]
  E --> U[UnexpectedError]
```

Se propagan como valores (`Result`/`XxxFailed`), no como excepciones.

## 6. Persistencia (Hive)

Hive es NoSQL. Una feature que persiste:

1. Abre su **caja** en el repositorio.
2. Documenta el **modelo de datos** en `docs/features/<feature>/data-model.md`
   (equivalente al ER, pero con cajas/documentos).

```mermaid
flowchart LR
  Repo[Repositorio] -->|openBox| Box[Hive Box]
  Box --> Doc[Documentos JSON]
```
