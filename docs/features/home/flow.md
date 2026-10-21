# Feature: Home (información del sistema)

## Flujo de usuario

1. Al arrancar, `AppShell` muestra el panel izquierdo y el contenido `home`.
2. `SystemInfoPanel` se monta y dispara `SystemInfoCubit.load()` (post-frame).
3. Mientras carga, muestra `DdProgress`. Al terminar, muestra las métricas del
   host. Si falla, muestra `DdAlert` con botón `Reintentar`.

## Cadena

```mermaid
flowchart LR
  Panel[SystemInfoPanel] -->|BlocBuilder| Cubit[SystemInfoCubit]
  Cubit -->|ISystemInfoService| Svc[SystemInfoService]
  Svc -->|ISystemInfoRepository| Repo[SystemInfoRepository]
  Repo -->|ISystemInfoSource| Src[SystemInfoSource]
  Src -->|IProcessRunner| Proc[ProcessRunner]
  Proc --> OS[/proc, /sys, uname, hostname/]
```

## Estados

```mermaid
stateDiagram-v2
  [*] --> Initial
  Initial --> Loading: load()
  Loading --> Loaded: GetSystemInfoSuccess
  Loading --> Failed: GetSystemInfoFailed
  Failed --> Loading: Reintentar
```

## Errores

| Falla | AppError | UI |
|---|---|---|
| Lectura del SO falla | `CouldNotExecute('system_info_read_failed')` | `DdAlert` + retry |

## Persistencia

Ninguna. La información se lee en vivo; no se almacena.
