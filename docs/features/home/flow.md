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

## Menú de energía (header del home)

El botón de apagar del header del home es un `DdSpeedDial` (`PowerDial`) con
cuatro acciones:

| Acción | Icono | Efecto |
|---|---|---|
| **Salir** | `logout` | `AppShellCubit.closeApp()` → `IAppLifecycle.close()` |
| **Apagar** | `power_settings_new` (danger) | `systemctl poweroff` |
| **Reiniciar app** | `refresh` | `systemctl restart dry_devil.service` (solo el servicio) |
| **Reiniciar dispositivo** | `restart_alt` | `systemctl reboot` (todo el host) |

Antes de ejecutar `systemctl` para apagar o reiniciar el dispositivo,
`PowerService` llama a `IAppShutdownCoordinator.run()` (flush de logs y parada
de bettercap). **Reiniciar app** no llama al coordinator: `systemd` detiene y
arranca la unidad, y su `ExecStop` ya limpia bettercap. Si el comando falla, el
cubit emite `PowerFailed(AppError)` y `PowerDial` muestra un `DdAlert` modal
con **Cerrar**; nunca se lanza una excepción.

```mermaid
flowchart LR
  Dial[PowerDial] -->|BlocListener| Cubit[PowerCubit]
  Cubit -->|IPowerService| Svc[PowerService]
  Svc -->|IAppShutdownCoordinator| Coord[ShutdownCoordinator]
  Svc -->|IPowerRepository| Repo[PowerRepository]
  Repo -->|IProcessRunner| Proc[systemctl poweroff / reboot / restart unit]
```

```mermaid
stateDiagram-v2
  [*] --> PowerIdle
  PowerIdle --> PowerRunning: requestAction(action)
  PowerRunning --> PowerIdle: restartApp success
  PowerRunning --> PowerRunning: shutdown/reboot success
  PowerRunning --> PowerFailed: RunPowerActionFailed
  PowerFailed --> PowerIdle: dismissError()
```

> Tras un apagado o reinicio del dispositivo el cubit permanece en
> `PowerRunning` porque el host ya se está apagando. Un reinicio de la app sí
> vuelve a `PowerIdle` cuando `systemd` acepta el comando.

> Alcance actual: solo el header de la pantalla de inicio. Los demás headers
> conservan su botón de apagar simple.

## Errores

| Falla | AppError | UI |
|---|---|---|
| Lectura del SO falla | `CouldNotExecute('system_info_read_failed')` | `DdAlert` + retry |

## Persistencia

Ninguna. La información se lee en vivo; no se almacena.
