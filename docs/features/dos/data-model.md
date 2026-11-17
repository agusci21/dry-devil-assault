# Modelo de datos: DoS

> **Estado al 2026-11-16.** El historial sigue en Hive; el modo monitor usa un
> **lease efímero en runtime** (JSON), no Hive.

## 1. Persistencia Hive: caja `dos_history`

`DosService` entrega cada sesión finalizada a `IDosHistoryRepository`;
`DosHistoryRepository` escribe el documento, aplica la retención y lo lee de
vuelta con `DosRunRecord.fromJson`. `DosCubit` consume el historial a través del
servicio y lo muestra al terminar, también después de reiniciar la app.

No se persisten payloads completos, credenciales, claves ni rutas locales. Solo
se registra la técnica, el objetivo y los parámetros operativos necesarios para
auditar la prueba.

### Documento `DosRunRecord`

```mermaid
erDiagram
    DOS_RUN_RECORD {
        string id PK
        datetime startedAt
        datetime finishedAt
        string techniqueId
        string family
        string target
        int port
        int durationSeconds
        int rate
        int concurrency
        string interfaceName
        string bssid
        string spoofSource
        int exitCode
        string outcome
        string errorCode
        map options
    }
```

| Campo | Tipo | Notas |
|---|---|---|
| `id` | `String` | Identificador de la ejecución y clave en Hive. |
| `startedAt` | `DateTime` | Inicio en UTC al serializar. |
| `finishedAt` | `DateTime?` | Puede faltar si la app se cerró abruptamente. |
| `techniqueId` | `String` | Id del catálogo (`deauth_flood`, `auth_flood`, …). |
| `family` | `DosFamily` | Familia declarativa de la técnica. |
| `target` | `String` | Host, resolver u objetivo normalizado; vacío en inalámbrico. |
| `port` | `int?` | Puerto cuando aplica. |
| `durationSeconds` | `int?` | Duración configurada. |
| `rate` | `int?` | Tasa configurada (pps o conn/s). |
| `concurrency` | `int?` | Concurrencia configurada. |
| `interfaceName` | `String?` | Interfaz usada por recursos/inalámbrico. En inalámbrico es la **interfaz en modo monitor** que recibió el argv. |
| `bssid` | `String?` | BSSID del AP en inalámbrico. |
| `spoofSource` | `String?` | Víctima spoofeada en amplificación. |
| `exitCode` | `int?` | Código de salida del binario. |
| `outcome` | `DosOutcome` | `completed`, `failed`, `cancelled` o `interrupted`. |
| `errorCode` | `String?` | Código normalizado cuando falla (`dos_process_failed`, …). |
| `options` | `Map<String,Object?>` | Flags primitivos de L4/L7/recursos (`flood`, `randSource`, `portSweep`, `tcpFlag`, `dataSize`, `ttl`, `sourcePort`, `window`, `fragment`, `tos`, `sourceIp`, `dataLength`, `path`, `concurrency`, `interval`, `tls`, `count`). Sin payloads. |

`outcome = none` solo se usa en la sesión viva antes de terminar; un registro de
historial debe tener un resultado final.

`DosService` guarda `bssid` en su campo dedicado, pero **no** guarda `client`,
la interfaz base ni la interfaz monitor por separado: el único dato de interfaz
es `interfaceName` (el monitor que ejecutó la técnica). Los flags de inalámbrico
no entran en `options`.

### Caja `dos_history`

- **Caja:** `dos_history`.
- **Clave:** `DosRunRecord.id` (String).
- **Valor:** `DosRunRecord.toJson()` (mapa JSON-like), con `family` y `outcome`
  serializados por `.name` y fechas en ISO-8601 UTC.
- **Retención:** 50 registros, los más recientes primero. Al superar el límite,
  `DosHistoryRepository` elimina los más antiguos.
- **Apertura:** lazy dentro de `HiveDosHistoryStore` (la integración), nunca en
  la UI ni en el cubit.
- **Lectura:** `fromJson` es tolerante. Un documento con campos requeridos
  faltantes o inválidos se descarta; los campos opcionales se degradan a `null`.
  La lista se ordena por `startedAt` descendente y se aplica el `limit` de la
  query.
- **Sin payloads:** el documento no incluye bytes, hex ni rutas de payload.
- **`options` tolerante:** un documento viejo sin `options` carga con `{}`. El
  reader solo acepta valores primitivos (String/num/bool/null) y descarta el
  resto.

```text
DosService
  → IDosHistoryRepository
    → DosHistoryRepository
      → IDosHistoryStore
        → HiveDosHistoryStore
          → Box<dynamic> 'dos_history'
```

`DosHistoryRepository.save(SaveDosRunCommand)` escribe con la clave del registro
y luego aplica la retención; `findAll(FindDosHistoryQuery)` devuelve los
registros más recientes hasta el límite pedido. Los fallos se normalizan como
`dos_history_save_failed` / `dos_history_load_failed` y se registran en el log;
una lectura fallida no rompe la UI (el servicio devuelve una lista vacía).

## 2. Capacidades de ejecución (runtime, no Hive)

`DosCapabilities` es una foto del equipo que devuelve el probe en cada
`dos.capabilities`/`start`; **no se persiste**.

| Campo | Tipo | Origen / uso |
|---|---|---|
| `isRoot` | `bool` | `id -u == 0`. Requisito de L4, recursos e inalámbrico. |
| `tools` | `Map<DosToolId, DosToolStatus>` | `which` + versión tolerante por binario. |
| `interfaces` | `List<String>` | `ip link`/`/sys/class/net`; interfaz de recursos y L4. |
| `monitorInterfaces` | `List<String>` | Interfaces `iw dev` con `type monitor`. |
| `wirelessInterfaces` | `List<DosWirelessInterface>` | De `iw dev`: `name`, `type` (`managed`/`monitor`/`other`), `phy`, `channel`, `frequencyMhz` (best-effort). |
| `iwAvailable` | `bool` | `iw dev` se pudo ejecutar. Si no, el motivo pide instalar `iw`. |
| `activeSessionId` | `String?` | Sesión DoS viva, para que SDUI/API puedan detenerla. |

Campos derivados (getters, sin serializar):

| Getter | Regla |
|---|---|
| `monitorableInterfaces` | Nombres de `wirelessInterfaces` con `type == managed` (se pueden conmutar). |
| `wirelessInterfaceOptions` | `monitorableInterfaces` primero y luego `monitorInterfaces`, sin duplicados. Es la allowlist de `interface` para inalámbrico. |
| `hasWirelessInterface` | Hay alguna monitor, alguna gestionada o alguna `type monitor`. |
| `wirelessUnavailableReason` | Motivo accionable cuando no hay ninguna: root, `iw` ausente o «No hay interfaz WiFi gestionada ni en modo monitor…». |

`DosTechniqueAvailability` sigue siendo el resultado calculado por el catálogo
(`available` + `reason`): root, binario (`mdk4`/`aireplay-ng`), `iw` e interfaz
WiFi. No se guarda.

## 3. Lease de modo monitor (runtime)

`MonitorModeLease` registra quién creó la interfaz en modo monitor para poder
restaurarla exactamente una vez. **No es Hive**: es un JSON efímero en el
directorio de runtime, compartido por la app y el daemon headless.

```mermaid
erDiagram
    MONITOR_MODE_LEASE {
        string baseInterface
        string monitorInterface
        bool owned
        bool alreadyMonitor
        datetime createdAt
        int ownerPid
    }
```

| Campo | Tipo | Notas |
|---|---|---|
| `baseInterface` | `String` | Interfaz gestionada original (p. ej. `wlan0`). |
| `monitorInterface` | `String` | Interfaz que quedó en modo monitor (`wlan0mon` u otra reportada por `airmon-ng`). |
| `owned` | `bool` | `true` solo si `airmon-ng start` la creó para este lease. Un lease `owned=false` es informativo y **nunca** se restaura. |
| `alreadyMonitor` | `bool` | `true` si la interfaz o un monitor ya existían antes de habilitar. |
| `createdAt` | `DateTime` | Marca UTC de creación del lease. |
| `ownerPid` | `int?` | PID que creó el lease `owned`; `null` en leases `owned=false` y en JSON viejos. |

- **Serialización:** `toJson()`/`fromJson()` con esos seis campos; un documento
  corrupto o incompleto devuelve `null`. Un JSON sin `ownerPid` se tolera y
  decodifica con `ownerPid: null` (lease huérfano).
- **Owner vivo:** `recoverStaleLease` omite el lease cuando `ownerPid` difiere
  del PID actual y `/proc/<ownerPid>` sigue existiendo. En ese caso conserva el
  lease y registra `monitor_mode_lease_foreign_owner`: otro proceso (daemon o app
  kiosco) todavía es dueño del monitor y no se debe tocar.
- **Owner muerto o ausente:** si `ownerPid` es `null` o `/proc/<pid>` ya no
  existe, el lease se considera huérfano y se restaura.
- **Lease no propio:** cuando la interfaz ya estaba en monitor, el manager
  devuelve un lease `owned=false` solo en memoria; no lo escribe en disco, no
  lleva `ownerPid` y la restauración de DoS lo ignora.
- **Escritura verificada:** `MonitorModeManager` escribe y vuelve a leer el
  lease. Si no coincide, considera que el enable falló y revierte el adaptador.

### Ruta del lease

Resolución de `RuntimeMonitorModeLeaseStore.defaultPath()`, en orden:

| Prioridad | Fuente | Ruta resultante |
|---|---|---|
| 1 | `DRY_DEVIL_MONITOR_LEASE` | Ruta exacta indicada. |
| 2 | `DRY_DEVIL_RUNTIME_DIR` | `$DRY_DEVIL_RUNTIME_DIR/dry-devil/monitor-mode-lease.json`. |
| 3 | `/run` escribible | `/run/dry-devil/monitor-mode-lease.json`. |
| 4 | `XDG_RUNTIME_DIR` | `$XDG_RUNTIME_DIR/dry-devil/monitor-mode-lease.json`. |
| 5 | Fallback | `<temp>/dry-devil/monitor-mode-lease.json`. |

`dry-devil` (nombre de directorio) y `monitor-mode-lease.json` (nombre de
archivo) son constantes del store. La app y el daemon corren como root en
producción, así que comparten `/run/dry-devil` sin depender de la sesión de
escritorio.

Todas las operaciones son best-effort: directorio ausente, documento corrupto o
filesystem no escribible degradan a `null`/no-op; la verificación de escritura
del manager evita dar por bueno un enable que no quedaría registrado.

### Ciclo de vida

```mermaid
stateDiagram-v2
    [*] --> SinLease
    SinLease --> Owned: airmon-ng crea el monitor + persistencia verificada
    SinLease --> NoOwned: ya estaba en monitor / monitor previo
    Owned --> Restaurado: stop / duración / salida / dispose
    Owned --> RestauracionParcial: falla un paso de restore
    RestauracionParcial --> Restaurado: recoverStaleLease (ownerPid muerto/ausente)
    Owned --> Conservado: recoverStaleLease con ownerPid vivo en otro proceso
    Conservado --> Restaurado: el owner muere y se reintenta recoverStaleLease
    NoOwned --> [*]: no se toca
    Restaurado --> [*]: lease borrado
```

La recuperación se dispara en tres puntos: el bootstrap de la app kiosco
(`lib/infrastructure/app_bootstrap.dart`, best-effort y sin bloquear el arranque),
el arranque del daemon headless (`remote_ui_composition.dart`) y
`DosService.start` antes de habilitar un nuevo monitor.

## 4. Acceso real (resumen)

```text
AppBootstrap.run                         # app kiosco, unawaited
  → IMonitorModeManager.recoverStaleLease()

remote_ui_composition (daemon)           # arranque headless
  → IMonitorModeManager.recoverStaleLease()

DosService.start (wireless)
  → IMonitorModeManager.recoverStaleLease()   # best-effort, antes de enable
  → IMonitorModeManager.enable(EnableMonitorModeQuery)
    → MonitorModeManager
      → IProcessRunner (nmcli/systemctl/airmon-ng/iw/ip)
      → IMonitorModeLeaseStore.write/read (JSON runtime, ownerPid)
  → WirelessArgvBuilder → argv con la interfaz monitor
  → DosProcessSupervisor
      → onFinished → DosService._restoreMonitor()   # exactamente una vez
  → IDosHistoryRepository.save (Hive dos_history)
```
