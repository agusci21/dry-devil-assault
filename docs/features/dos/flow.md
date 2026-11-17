# Feature: DoS

## Objetivo

Permitir seleccionar una técnica de denegación de servicio de un catálogo,
configurar el objetivo y sus parámetros, confirmar el riesgo, ejecutarla y
detenerla en cualquier momento. La UI local es touch-first (480x320) y el mismo
contrato `IDosService` alimenta también la SDUI y la control API.

El backend real cubre **transporte (L4)**, **aplicación (L7)**, **recursos** e
**inalámbrico v1** (`deauth_flood`, `auth_flood`, `beacon_flood`).
Amplificación sigue declarada en el catálogo y deshabilitada con
`Backend pendiente para esta familia.`.

> **Uso autorizado únicamente.** Redes propias, auditorías contratadas o
> réplicas de laboratorio. El operador conserva la autorización escrita.

## Alcance inalámbrico v1

| Técnica | Binario | argv exacto | Parámetros |
|---|---|---|---|
| `deauth_flood` | `aireplay-ng` (`aircrack-ng`) | `aireplay-ng --deauth 0 -a <bssid> [-c <cliente>] <iface_monitor>` | `interface` (obligatoria), `bssid` (obligatoria), `client` (opcional), `duration` |
| `auth_flood` | `mdk4` | `mdk4 <iface_monitor> a [-a <bssid>]` | `interface` (obligatoria), `bssid` (opcional), `duration` |
| `beacon_flood` | `mdk4` | `mdk4 <iface_monitor> b` | `interface` (obligatoria), `duration` |

- **Requisitos:** root, binario instalado, interfaz WiFi gestionada o ya en modo
  monitor, y `iw` para detectarla. `deauth_flood` exige además BSSID.
- **Modo monitor:** `DosService` pide un lease a `IMonitorModeManager.enable`,
  que conmuta la interfaz gestionada (o reutiliza un monitor existente) antes de
  construir el argv. Al terminar, `_restoreMonitor()` devuelve la interfaz a
  modo gestionado y reinicia NetworkManager/wpa_supplicant/avahi.
- **BSSID/cliente:** MAC `aa:bb:cc:dd:ee:ff`; se rechaza la MAC todo ceros
  (`00:00:00:00:00:00`). `auth_flood` sin BSSID delega en `mdk4` la elección de
  AP visibles.
- **No captura ni escanea:** DoS no abre captura, no hace channel hopping, no
  elige canal y no descubre APs por su cuenta. El BSSID lo aporta el operador o
  lo elige `mdk4`.
- **No restaura un monitor ajeno:** si la interfaz ya estaba en monitor
  (`owned=false`), la sesión la usa y no la toca al terminar.

## Cadena de responsabilidades

```mermaid
flowchart TD
    UI[DosPanel<br/>UI local] --> C[DosCubit]
    C --> S[IDosService<br/>DosService]
    SDUI[SDUI dos] -.-> S
    API[Control API dos.*] -.-> S

    S --> CAT[DosTechniqueCatalog]
    CAT --> SPEC[DosTechniqueSpec]
    CAT --> AVAIL[DosTechniqueAvailability]
    CAT -->|builderFor| B[WirelessArgvBuilder]
    B --> ARGV[List String argv<br/>iface monitor]

    S -->|1 enable / 2 restore| MM[IMonitorModeManager<br/>MonitorModeManager]
    MM --> LEASE[(runtime lease JSON<br/>/run/dry-devil)]
    MM --> CMDS[IProcessRunner<br/>nmcli · systemctl · airmon-ng · iw · ip]

    S --> SUP[DosProcessSupervisor]
    SUP --> R[IDosRepository<br/>DosRepository]
    R --> RUN[IProcessRunner<br/>startDetached / start]
    R --> PROBE[IDosToolProbe<br/>DosToolProbe]

    S --> HR[IDosHistoryRepository]
    HR --> STORE[IDosHistoryStore]
    STORE --> HIVE[(Hive dos_history)]

    SUP -->|onFinished| S
```

- **UI local:** `DosPanel` usa `DosCubit`; el cubit llama a `IDosService`.
- **Servicio:** `DosService` valida confirmación, sesión única, familia con
  backend, disponibilidad y duración; para inalámbrico habilita el monitor,
  sustituye `interface` por la interfaz monitor en el config efectivo, construye
  el argv y delega en el supervisor. El callback `onFinished` restaura el lease
  una sola vez y recién después persiste el historial.
- **Catálogo:** `DosTechniqueCatalog` es la única fuente de técnicas, familias,
  requisitos, parámetros y defaults. `supportsFamily` habilitó `wireless` v1;
  solo `amplification` sigue devolviendo `pendingBackendReason`.
- **Disponibilidad:** se calcula con `DosCapabilities`. El probe real comprueba
  root con `id -u`, presencia/versión de `hping3`, `nping`, `siege`,
  `slowhttptest`, `yersinia`, `arping`, `macof`, `mdk4` y `aireplay-ng`, e
  interfaces con `ip` + `iw dev`.
- **Builders:** traducen `DosRunConfig` a `Result<List<String>>`; no lanzan
  procesos y nunca usan un shell. `WirelessArgvBuilder` solo recibe la interfaz
  ya en modo monitor.
- **Repositorio de procesos:** `DosRepository` usa
  `IDetachedProcessRunner.startDetached` cuando está disponible (`setsid`, sin
  `-w`, PGID = PID) y degrada a `IProcessRunner.start`. No crea procesos
  directamente ni usa shell.
- **Supervisor:** mantiene una única sesión, recoge stdout/stderr con throttle
  de 20 líneas/s, aplica el corte por duración y garantiza un único evento
  final. Al detener envía SIGINT al PGID, espera 3 s, fuerza SIGKILL y espera 1
  s más.
- **Historial:** `DosHistoryRepository` persiste en Hive `dos_history` con
  retención de 50 registros y lectura tolerante.

SDUI y control API comparten `IDosService`. Las operaciones
`dos.capabilities`, `dos.start`, `dos.stop` y `dos.history` están registradas en
ambos composition roots, y la pantalla remota `dos` está en el menú SDUI. La
autorización no se pide con un switch: vive en el README raíz; `confirmed=true`
es la confirmación explícita.

## Flujo de ejecución

1. `DosService.start` exige `confirmed=true`, rechaza una segunda sesión
   (`dos_session_already_running`) y verifica que la familia tenga backend.
2. El probe determina root, binarios, interfaces WiFi y monitores. Si la técnica
   no está disponible, devuelve `dos_unavailable` con el motivo.
3. Para `DosFamily.wireless`, el servicio espera cualquier restauración previa,
   ejecuta `recoverStaleLease()` (best-effort) y llama a
   `IMonitorModeManager.enable` con la interfaz base. `recoverStaleLease`
   conserva el lease si `ownerPid` pertenece a otro proceso vivo; si es `null` o
   el PID ya no existe, lo trata como huérfano. El manager:
   - reutiliza el lease propio si sigue vivo y en monitor;
   - reutiliza un monitor existente (`owned=false`, no se restaura);
   - o ejecuta `nmcli disconnect`, detiene NetworkManager/wpa_supplicant,
     `airmon-ng check kill`, `airmon-ng start <base>`, resuelve el nombre del
     monitor y persiste el lease con `ownerPid` (con verificación de lectura).
4. El builder produce el argv con `iface_monitor`. `DosRepository` lo lanza en
   una sesión propia con `startDetached` o con `IProcessRunner.start` (sin
   shell).
5. La duración configurada programa el corte; al vencer, el supervisor finaliza
   como `completed` y llama a `onFinished`.
6. **Detener:** `stop()` envía SIGINT al PGID; si a los 3 s sigue vivo, SIGKILL
   y 1 s más. El resultado es `cancelled`.
7. `onFinished` ejecuta `_restoreMonitor()` (idempotente y compartido con los
   abortos de arranque) y luego guarda el `DosRunRecord`.
8. `dispose()` y el cierre de la app detienen la sesión como `interrupted`; el
   callback de restauración corre dentro del timeout de 15 s de
   `AppShutdownCoordinator`.

## Estados de preflight y fallos

| Estado | Dónde se detecta | Resultado |
|---|---|---|
| Sin root | `DosCapabilities.isRoot` / catálogo | Técnica deshabilitada: «Requiere privilegios de root.»; `start` → `dos_unavailable`. |
| Sin `iw` | `DosToolProbe` (`iw dev` falla) | `iwAvailable=false`; `wirelessUnavailableReason` pide instalar `iw`; `start` → `dos_unavailable`. |
| Sin interfaz WiFi | `iw dev` sin `managed`/`monitor` | «No hay interfaz WiFi gestionada ni en modo monitor…»; `start` → `dos_unavailable`. |
| Sin binario | `tools[mdk4/aireplayNg].installed == false` | «Falta `<binario>` (paquete `<paquete>`).» |
| Sin BSSID (`deauth_flood`) | `DosState` y `WirelessArgvBuilder` | `InvalidOperation('dos_invalid_bssid')`; la UI bloquea el avance. |
| Cliente/BSSID todo ceros o mal formado | `DosArgvSupport.isUsableMac` | `dos_invalid_client` / `dos_invalid_bssid`. |
| Monitor enable failed | `MonitorModeManager.enable` | Rollback + `dos_monitor_enable_failed`; no hay sesión ni historial. |
| Monitor restore failed | `restore`/`recoverStaleLease` | Log `dos.monitor_restore_failed`; si es parcial, el lease se conserva; el outcome de la corrida no cambia. |
| Sesión activa | `DosProcessSupervisor.activeSession` | `CouldNotExecute('dos_session_already_running')`. |

Estos estados se reflejan en la UI con la técnica deshabilitada y el motivo; en
SDUI/control API, con `wirelessUnavailableReason` y los mismos textos de
`dosErrorMessage`.

## Matriz de fallos y restauración

| Escenario | Lease | Restauración | Resultado |
|---|---|---|---|
| Enable falla antes de crear el monitor (interfaz inválida, error de `airmon-ng start`) | No se persiste | `_restoreLease` revierte el monitor candidato y reinicia NetworkManager/wpa_supplicant/avahi/nmcli | `dos_monitor_enable_failed` |
| Fallo después de tocar NetworkManager (comando de enable con error) | No se persiste | El rollback vuelve a `managed`, levanta la interfaz y arranca los servicios detenidos | `dos_monitor_enable_failed`; la corrida no llega al supervisor |
| Fallo de persistencia (escritura o read-back distinto) | No se persiste | Rollback completo; sin lease un crash dejaría el adaptador en monitor | `monitor_mode_lease_write_failed` → `dos_monitor_enable_failed` |
| Fallo del builder o del arranque del proceso tras el enable | Lease vivo en memoria | `_abortStart` → `_restoreMonitor()`; el error original gana | `dos_invalid_*` / `dos_start_failed` |
| Stop manual | Lease vivo | SIGINT → 3 s → SIGKILL → 1 s; luego restore | `cancelled` |
| Límite de duración | Lease vivo | Supervisor finaliza por timer y ejecuta `onFinished` | `completed` |
| Salida natural | Lease vivo | `onFinished` restaura | `completed` (exit 0) / `failed` (exit ≠ 0) |
| Dispose o cierre de la app | Lease vivo | `interrupted`; restore dentro de los 15 s del shutdown | `interrupted` |
| Crash del proceso/app | Lease persistido en runtime con `ownerPid` | `recoverStaleLease` best-effort al arrancar la app kiosco (`app_bootstrap.dart`, sin bloquear), al arrancar el daemon headless (`remote_ui_composition.dart`) y antes de cada corrida inalámbrica | Restauración diferida |
| `ownerPid` de otro proceso vivo | Lease conservado | `recoverStaleLease` no toca la interfaz; registra `monitor_mode_lease_foreign_owner` | El proceso dueño sigue operando; se reintenta cuando muere |
| `ownerPid` ausente (JSON viejo) o proceso muerto | Lease huérfano | Se restaura la interfaz y se borra el lease | Restauración normal |
| Restauración parcial (un paso de `ip`/`iw`/`systemctl`/`nmcli` falla) | **Se conserva** | Se intentan todos los pasos y se agregan fallos; reintenta el próximo arranque o `recoverStaleLease` | `monitor_mode_restore_incomplete`; se loguea, la corrida ya terminó |
| Monitor ya existente o creado por otro proceso | `owned=false` (no se persiste) | No se restaura: DoS nunca baja un monitor que no creó | La sesión usa ese monitor tal cual |

`MonitorModeManager` serializa `enable`, `restore` y `recoverStaleLease` en una
cola para que el arranque y una corrida nueva no conmuten el mismo adaptador a
la vez.

## Estados del wizard

```mermaid
stateDiagram-v2
    [*] --> loadingCapabilities
    loadingCapabilities --> selectingFamily: capacidades listas
    loadingCapabilities --> failed: error de capacidades
    selectingFamily --> selectingTechnique: familia elegida
    selectingTechnique --> configuringTarget: técnica elegida
    configuringTarget --> configuringParams: objetivo/interfaz válidos
    configuringParams --> confirming: parámetros válidos
    confirming --> configuringParams: editar
    confirming --> running: Iniciar (app bar)
    running --> finished: completed
    running --> failed: failed / dos_monitor_enable_failed / error de arranque
    running --> finished: cancelled / interrupted
    finished --> selectingFamily: nuevo
    failed --> selectingFamily: reintentar
```

`DosOutcome` distingue `none`, `completed`, `failed`, `cancelled` e
`interrupted`. Solo puede existir una sesión DoS activa; un segundo `start` se
rechaza con `CouldNotExecute('dos_session_already_running')`.

## Errores

| Falla | `AppError` | UI |
|---|---|---|
| Técnica desconocida | `InvalidOperation('dos_unknown_technique')` | `DdAlert` y sin ejecución |
| Objetivo vacío o inválido | `InvalidOperation('dos_invalid_target')` | Campo marcado, avance deshabilitado |
| Puerto fuera de rango | `InvalidOperation('dos_invalid_port')` | `DdAlert` con el campo |
| Tasa inválida | `InvalidOperation('dos_invalid_rate')` | `DdAlert` |
| Concurrencia inválida | `InvalidOperation('dos_invalid_concurrency')` | `DdAlert` |
| Duración inválida | `InvalidOperation('dos_invalid_duration')` | `DdAlert` |
| Intervalo inválido | `InvalidOperation('dos_invalid_interval')` | `DdAlert` |
| Ruta HTTP inválida | `InvalidOperation('dos_invalid_path')` | `DdAlert` |
| Interfaz inválida/ausente | `InvalidOperation('dos_invalid_interface')` | Selector deshabilitado con motivo |
| BSSID/cliente inválido | `InvalidOperation('dos_invalid_bssid' / 'dos_invalid_client')` | `DdAlert`; la MAC todo ceros se rechaza |
| Fuente spoofeada inválida | `InvalidOperation('dos_invalid_spoof_source')` | `DdAlert` |
| Payload no permitido | `InvalidOperation('dos_invalid_payload')` | Selector restringido a la allowlist |
| Cantidad inválida | `InvalidOperation('dos_invalid_count')` | `DdAlert` |
| Familia sin backend | `InvalidOperation('dos_family_pending_backend')` | Solo amplificación, deshabilitada con el motivo |
| Binario ausente | `DosTechniqueAvailability.unavailable` | Técnica deshabilitada con motivo (`mdk4`, `aireplay-ng`, …) |
| Falta root / `iw` / interfaz WiFi | `DosTechniqueAvailability.unavailable` | Técnica deshabilitada con motivo accionable |
| Monitor enable failed | `CouldNotExecute('dos_monitor_enable_failed')` | «No se pudo activar el modo monitor…» |
| Monitor restore failed | Log `dos.monitor_restore_failed` / `monitor_mode_restore_incomplete` | Texto de error, sin bloquear el resultado |
| Técnica no disponible al iniciar | `CouldNotExecute('dos_unavailable', details: motivo)` | Consola con el motivo |
| Sesión activa | `CouldNotExecute('dos_session_already_running')` | Aviso, no inicia otra |
| Confirmación ausente | `InvalidOperation('dos_confirmation_required')` | Bloqueo del `start` |
| Bandera TCP inválida | `InvalidOperation('dos_invalid_tcpFlag')` | `DdAlert` y avance deshabilitado |
| Flags L4/opciones L7 fuera de rango | `InvalidOperation('dos_invalid_<flag>')` | `DdAlert` con el campo |
| Sin sesión activa al detener | `InvalidOperation('dos_no_active_session')` | Aviso, no hay nada que detener |
| El proceso no arranca | `CouldNotExecute('dos_start_failed')` | Consola con error |
| El proceso falla o sale con código ≠ 0 | `dos_process_failed` en el evento/registro | Resultado `failed` con el código |

Los builders emiten `dos_invalid_<campo>`; el servicio, el supervisor y el
repositorio añaden los errores de capacidad, sesión y proceso. El historial
registra el `errorCode` final sin payloads.

La SDUI traduce los errores a español con el mismo `dosErrorMessage` que la UI
local (sin códigos `dos_*` ni `details` visibles) y permite detener desde
remoto una sesión iniciada localmente usando `capabilities.activeSessionId`.

## Flujo de usuario

1. **Familia:** cinco tarjetas con icono y descripción. La advertencia de uso
   autorizado vive en el README, no se duplica en la UI.
2. **Técnica:** lista filtrada por familia; las no disponibles se deshabilitan
   con el motivo devuelto por `availability`. Transporte, aplicación, recursos e
   inalámbrico muestran sus técnicas ejecutables según root/binario/interfaz;
   amplificación muestra `Backend pendiente para esta familia.`. El avance es un
   botón icónico (flecha/check/bloqueo) en la misma fila que «Riesgo …», sin
   texto redundante; el `Semantics` conserva la etiqueta accesible.
3. **Objetivo:** para L4, IP y, cuando aplica, puerto; para L7, IP + puerto
   HTTP(S) + ruta + `tls` (la URL se compone internamente); para recursos,
   interfaz y, en `arp_flood`/`tcp_exhaustion`, IP objetivo. Para inalámbrico se
   elige la interfaz de `wirelessInterfaceOptions` («Ya en modo monitor» o «Se
   cambiará a modo monitor») y el BSSID/cliente con el selector de MAC. Arranca
   en la IP local detectada (no loopback) y respeta la edición manual del
   operador. El objetivo con hostname/vhost en la UI local sigue pendiente;
   SDUI y control API sí aceptan host.
4. **Parámetros:** se renderizan desde `DosParamSpec` con defaults conservadores
   (duración 30 s, tasa 100, concurrencia 10). Los flags L4 (`flood`,
   `randSource`, `portSweep`, `tcpFlag`, `dataSize`, `ttl`, `sourcePort`,
   `window`, `fragment`, `tos`, `sourceIp`, `dataLength`), las opciones L7
   (`path`, `concurrency`, `interval`, `tls`, `rate` en conn/s), los parámetros
   de recursos (`interface`, `count`, `interval`, `port`, `rate`) y los de
   inalámbrico (`client` como avanzado) viven en **Opciones avanzadas**; los
   valores numéricos aceptan steppers y edición manual. `duration` de
   inalámbrico no se pasa al binario: la corta el supervisor.
5. **Confirmación:** resumen plegable de técnica, objetivo, puerto, ruta, TLS,
   intervalo, duración, tasa, flags activos, interfaz y BSSID/cliente. La acción
   `Iniciar` en el app bar es la confirmación explícita; no hay switch de
   autorización ni de riesgo.
6. **Ejecución:** consola viva, elapsed y estado. La acción `Detener` vive en el
   app bar, no en el cuerpo ni en el footer. Al terminar, resultado, motivo y
   acceso al historial. Si la restauración del monitor falla, se muestra el
   error y el lease queda para reintentar.

**Navegación:** «Atrás» y «Siguiente» viven en el app bar del shell (chevrons
izquierdo/derecho), no en el footer. En DoS las acciones primarias `Iniciar`
y `Detener` también viven en el app bar y no se duplican en el footer ni en el
cuerpo; el cuerpo solo muestra estado, resumen, consola e historial. Esta regla
es global y está documentada en `AGENTS.md` y en el skill `design-system`.
