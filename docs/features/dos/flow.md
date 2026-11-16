# Feature: DoS

## Objetivo

Permitir seleccionar una técnica de denegación de servicio de un catálogo,
configurar el objetivo y sus parámetros, confirmar el riesgo, ejecutarla y
detenerla en cualquier momento. La UI local es touch-first (480x320) y el mismo
contrato `IDosService` alimenta también la SDUI y la control API.

Hoy el backend real cubre las familias **transporte (L4)**, **aplicación (L7)**
y **recursos**, con opciones avanzadas. Inalámbrico y amplificación están
declaradas en el catálogo, pero deshabilitadas.

> **Uso autorizado únicamente.** Redes propias, auditorías contratadas o
> réplicas de laboratorio. El operador conserva la autorización escrita.

## Cadena de responsabilidades

```mermaid
flowchart TD
    UI[DosPanel<br/>UI local] --> C[DosCubit]
    C --> S[IDosService<br/>DosService]
    S --> CAT[DosTechniqueCatalog]
    CAT --> SPEC[DosTechniqueSpec]
    CAT --> AVAIL[DosTechniqueAvailability]
    CAT -->|builderFor| B[IDosArgvBuilder]
    B --> ARGV[List String argv]
    S --> SUP[DosProcessSupervisor]
    SUP --> R[IDosRepository<br/>DosRepository]
    R --> RUN[IProcessRunner]
    R --> PROBE[IDosToolProbe<br/>DosToolProbe]
    S --> HR[IDosHistoryRepository<br/>DosHistoryRepository]
    HR --> STORE[IDosHistoryStore<br/>HiveDosHistoryStore]
    STORE --> HIVE[(Hive dos_history)]
    SDUI[SDUI dos] -.-> S
    API[Control API dos.*] -.-> S
```

- **UI local:** `DosPanel` usa `DosCubit`; el cubit llama a `IDosService`.
- **Servicio:** `DosService` valida confirmación y sesión única, consulta el
  catálogo, ejecuta el probe de capacidades, elige el builder y delega en el
  supervisor. Solo acepta familias con backend real (transporte, aplicación y
  recursos).
- **Catálogo:** `DosTechniqueCatalog` es la única fuente de técnicas, familias,
  requisitos, parámetros y defaults. `supportsFamily` habilita transporte (L4),
  aplicación (L7) y recursos; inalámbrico y amplificación devuelven
  `pendingBackendReason`.
- **Disponibilidad:** se calcula con `DosCapabilities`. El probe real comprueba
  root con `id -u` y presencia/versión de `hping3`, `nping`, `siege`,
  `slowhttptest`, `yersinia`, `arping` y `macof` con `which`. Una técnica no
  disponible se muestra deshabilitada con el motivo (root, binario ausente o
  familia sin backend).
- **Builders:** traducen `DosRunConfig` a `Result<List<String>>`; no lanzan
  procesos y nunca usan un shell.
- **Repositorio de procesos:** `DosRepository` usa
  `IDetachedProcessRunner.startDetached` cuando está disponible (`setsid`, sin
  `-w`, PGID = PID) para lanzar argv, y `IDosToolProbe` para capacidades; no crea
  procesos directamente ni usa shell. Si el runner no soporta el modo detached,
  degrada a `IProcessRunner.start` con señales directas.
- **Supervisor:** `DosProcessSupervisor` mantiene una única sesión activa,
  recoge stdout/stderr con throttle de 20 líneas/s, aplica el corte por duración
  y garantiza un único evento final. Al detener envía las señales al grupo de
  procesos (`Process.killPid(-pid, signal)`) para no dejar workers de
  `siege`/`slowhttptest` huérfanos.
- **Historial:** `DosHistoryRepository` persiste en Hive `dos_history` con
  retención de 50 registros y lectura tolerante.

SDUI y control API comparten `IDosService` con la UI local. Las operaciones
`dos.capabilities`, `dos.start`, `dos.stop` y `dos.history` están registradas en
ambos composition roots, y la pantalla remota `dos` está en el menú SDUI. La
autorización no se pide con un switch: vive en el README raíz; `confirmed=true`
es la confirmación explícita.

## Ejecución y parada

1. `DosService.start` exige `confirmed=true`, rechaza una segunda sesión y
   verifica que la familia tenga backend (`dos_family_pending_backend`).
2. El probe real determina root y binarios. Si la técnica no está disponible,
   devuelve `dos_unavailable` con el motivo.
3. El builder produce el argv; `DosRepository` lo lanza en una sesión propia con
   `startDetached` (`setsid`, sin `-w`) cuando el runner lo soporta, o con
   `IProcessRunner.start` como fallback (sin shell).
4. El supervisor encola la salida y emite como máximo 20 líneas/s. La duración
   configurada programa el corte; al vencer, la sesión termina como
   `completed`.
5. **Detener:** `stop()` llama a `interrupt()` (SIGINT al PGID). Si el proceso
   sigue vivo a los 3 s, el supervisor llama a `forceKill()` (SIGKILL al PGID) y
   espera 1 s más. El resultado es `cancelled`. Los workers de `siege` no
   sobreviven porque comparten el PGID del líder creado por `setsid`.
6. `dispose()` y el cierre de la app detienen la sesión como `interrupted`.
   Nunca queda más de una sesión activa.

## Historial

Cada sesión finalizada se guarda una vez en `DosRunRecord`:

- Caja Hive `dos_history`, clave `DosRunRecord.id`.
- Retención de 50 registros, los más recientes primero.
- `DosRunRecord.fromJson` es tolerante: descarta documentos corruptos o con
  campos requeridos inválidos y degrada los opcionales a `null`.
- La caja se abre de forma lazy en `HiveDosHistoryStore`, no en la UI ni en el
  cubit.
- No se guardan payloads, credenciales ni rutas locales.

## Estados del wizard

```mermaid
stateDiagram-v2
    [*] --> loadingCapabilities
    loadingCapabilities --> selectingFamily: capacidades listas
    loadingCapabilities --> failed: error de capacidades
    selectingFamily --> selectingTechnique: familia elegida
    selectingTechnique --> configuringTarget: técnica elegida
    configuringTarget --> configuringParams: objetivo válido
    configuringParams --> confirming: parámetros válidos
    confirming --> configuringParams: editar
    confirming --> running: Iniciar (app bar)
    running --> finished: completed
    running --> failed: failed / error de arranque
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
| BSSID/cliente inválido | `InvalidOperation('dos_invalid_bssid' / 'dos_invalid_client')` | `DdAlert` |
| Fuente spoofeada inválida | `InvalidOperation('dos_invalid_spoof_source')` | `DdAlert` |
| Payload no permitido | `InvalidOperation('dos_invalid_payload')` | Selector restringido a la allowlist |
| Cantidad inválida | `InvalidOperation('dos_invalid_count')` | `DdAlert` |
| Familia sin backend | `InvalidOperation('dos_family_pending_backend')` | Técnicas deshabilitadas con el motivo |
| Binario ausente | `DosTechniqueAvailability.unavailable` | Técnica deshabilitada con motivo |
| Falta root | `DosTechniqueAvailability.unavailable` | Técnica deshabilitada con motivo |
| Falta modo monitor | `DosTechniqueAvailability.unavailable` | Instructivo y bloqueo |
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
   con el motivo devuelto por `availability`. Transporte, aplicación y recursos
   muestran sus técnicas ejecutables (con root/binario presente); inalámbrico y
   amplificación muestran `Backend pendiente para esta familia.`. El avance es un
   botón icónico (flecha/check/bloqueo) en la misma fila que «Riesgo …», sin
   texto redundante; el `Semantics` conserva la etiqueta accesible.
3. **Objetivo:** para L4, IP y, cuando aplica, puerto; para L7, IP + puerto
   HTTP(S) + ruta + `tls` (la URL se compone internamente); para recursos,
   interfaz y, en `arp_flood`/`tcp_exhaustion`, IP objetivo. Arranca en la IP
   local detectada (no loopback) y respeta la edición manual del operador. El
   objetivo con hostname/vhost en la UI local sigue pendiente; SDUI y control API
   sí aceptan host. BSSID/cliente pertenece a inalámbrico, todavía deshabilitado.
4. **Parámetros:** se renderizan desde `DosParamSpec` con defaults conservadores
   (duración 30 s, tasa 100, concurrencia 10). Los flags L4 (`flood`,
   `randSource`, `portSweep`, `tcpFlag`, `dataSize`, `ttl`, `sourcePort`,
   `window`, `fragment`, `tos`, `sourceIp`, `dataLength`), las opciones L7
   (`path`, `concurrency`, `interval`, `tls`, `rate` en conn/s) y los parámetros
   de recursos (`interface`, `count`, `interval`, `port`, `rate`) viven en
   **Opciones avanzadas**; los valores numéricos aceptan steppers y edición
   manual.
5. **Confirmación:** resumen plegable de técnica, objetivo, puerto, ruta, TLS,
   intervalo, duración, tasa, flags activos e interfaz. La acción `Iniciar` en el
   app bar es la confirmación explícita; no hay switch de autorización ni de
   riesgo.
6. **Ejecución:** consola viva, elapsed y estado. La acción `Detener` vive en el
   app bar, no en el cuerpo ni en el footer. Al terminar, resultado, motivo y
   acceso al historial.

**Navegación:** «Atrás» y «Siguiente» viven en el app bar del shell (chevrons
izquierdo/derecho), no en el footer. En DoS las acciones primarias `Iniciar`
y `Detener` también viven en el app bar y no se duplican en el footer ni en el
cuerpo; el cuerpo solo muestra estado, resumen, consola e historial. Esta regla
es global y está documentada en `AGENTS.md` y en el skill `design-system`.
