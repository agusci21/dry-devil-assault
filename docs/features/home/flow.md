# Feature: Home (información del sistema)

## Flujo de usuario

1. Al arrancar, `AppShell` muestra el panel izquierdo y el contenido `home`.
2. `SystemInfoPanel` se monta y dispara `SystemInfoCubit.load()` (post-frame).
3. Mientras carga, muestra `DdProgress`. Al terminar, muestra las métricas del
   host. Si falla, muestra `DdAlert` con botón `Reintentar`.
4. La tarjeta **Software requerido** (ver `docs/features/software/flow.md`)
   muestra las herramientas exigidas y, al final, una sección **Software
   opcional** con las herramientas de Router Audit (Nuclei, Chromium/WebDriver,
   Hydra, RouterSploit, ZAP, OpenVAS/GVM) y las de WiFi. Las opcionales no
   bloquean el arranque ni entran en la instalación automática por apt.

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
