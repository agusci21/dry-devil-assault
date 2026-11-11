# Feature: control API (v1)

## Objetivo

Exponer las operaciones de Dry Devil a otro dispositivo mediante un protocolo
NDJSON único, con tres transportes: Bluetooth SPP (byte de modo `0x01`), TCP
local en `127.0.0.1:8765` y HTTP/WebSocket opt-in en `0.0.0.0:8766` (HTTP) o
`0.0.0.0:8767` (HTTPS). El servidor TCP corre en un binario Dart **headless**
(`dry-devil-control.service`, `tool/control/main.dart`); el listener HTTP/WS
vive en la app y se controla desde Ajustes. En todos los casos solo se atienden
operaciones del catálogo: no hay shell ni dependencia de X/Flutter en el
servicio headless.

El contrato de mensajes, framing y códigos de error está en
[`protocol.md`](protocol.md).

> Uso autorizado únicamente: equipos propios o con permiso explícito.

## Arranque

El camino principal es systemd: `dry-devil-control.service` ejecuta
`/opt/dry_devil/dry_devil_control --port 8765` (AOT, sin Flutter). Arranca en
boot y funciona en una Pi headless.

La app Flutter conserva un `IControlServer` registrado en el composition root y
lo intenta arrancar después de `runApp` (patrón debug_http): si el servicio
headless ya ocupa el puerto, el bind falla, se loguea `control_api.start_failed`
y el kiosk sigue. El listener HTTP/WS es otro adaptador embebido y opt-in; no
sustituye al servicio headless. La adopción visual del bus para `impactUi`
sigue pendiente.

```mermaid
sequenceDiagram
  participant B as AppBootstrap
  participant I as IoCManager
  participant C as ControlServer
  participant R as OperationRegistry
  participant L as IAppLogger
  B->>I: get<IControlServer>()
  I-->>B: ControlServer(codec, registry, uiBus, input)
  B->>C: start() (unawaited)
  alt bind OK
    C-->>B: StartControlServerSuccess(port)
    Note over C: acepta conexiones y atiende NDJSON
  else bind falla
    C-->>B: StartControlServerFailed(CouldNotExecute('control_bind_failed'))
    B->>L: error control_api.start_failed
    Note over B: la app continúa sin control API
  end
  alt excepción inesperada en start()
    B->>L: error control_api.bootstrap_failed
    Note over B: se traga; el arranque sigue
  end
```

## Arranque del listener HTTP/WS

El listener HTTP/WS **no arranca solo**: depende de **Ajustes → API por WiFi**
(que persiste `remoteApiEnabled`, `remoteHttpsEnabled`, `remoteAuthEnabled`,
`remoteApiToken`, `remoteHttpPort`, `remoteHttpsPort`). Al guardar, el cubit
llama a `IRemoteAccessRuntime.apply`; en boot, `AppBootstrap` aplica la
configuración solo si está habilitada.

```mermaid
sequenceDiagram
  participant O as Operador
  participant S as Ajustes
  participant C as RemoteAccessCubit
  participant R as RemoteAccessRuntime
  participant G as IRemoteAccessService
  participant H as ControlHttpServer

  alt Arranque de la app
    G-->>R: read() (configuración persistida)
    alt remoteApiEnabled = false
      R-->>R: no abre ningún socket
    else remoteApiEnabled = true
      R->>H: start(port, useTls, requireAuth, token)
    end
  else Operador cambia un switch
    O->>S: API por WiFi / HTTPS / Exigir token
    S->>C: toggle…
    C->>R: apply(config)
    R->>G: set(config)
    opt auth activa y token vacío
      R->>R: TokenGenerator.generate() (CSPRNG)
    end
    R->>H: stop() si estaba corriendo
    R->>H: start(httpsPort si HTTPS, si no httpPort)
    alt bind OK
      H-->>R: StartControlHttpSuccess(port, scheme)
      R-->>C: RemoteApiStatusSuccess
    else bind/certificado falla
      H-->>R: StartControlHttpFailed(CouldNotExecute)
      R-->>C: RemoteApiStatusFailed
      C-->>S: DdAlert + reintentar
    end
  end
```

- El **único** listener HTTP/WS se elige con el switch HTTPS: `8767` con TLS o
  `8766` sin TLS. Nunca ambos.
- Si el bind falla en boot, se registra `control_api.remote_start_failed` y la
  app sigue. En Ajustes el error se muestra como `AppError` normalizado.
- El certificado se carga desde `/etc/dry-devil/tls/`; si falta,
  `TlsCertificateProvider` lo genera con `openssl` antes de `bindSecure`.
- El token solo se genera si la autenticación está activa y no hay uno guardado.
  Regenerarlo o desactivar la autenticación pasa por el mismo `apply`.

## Cadena de capas

```mermaid
flowchart LR
  CL["Cliente<br/>Android / script"] -->|"BT: modo 0x01"| BT["scripts/bt/btshell.py<br/>puente TCP"]
  CL -->|"TCP NDJSON"| SRV
  CL -->|"HTTP/WS + token"| HTTP["ControlHttpServer<br/>IControlHttpServer"]
  BT -->|"127.0.0.1:8765"| SRV
  HTTP -->|"frames NDJSON"| SES["ControlSession"]
  SRV["ControlServer<br/>IControlServer"] --> SES
  SES -->|"catalog() / find()"| REG["OperationRegistry<br/>IOperationRegistry"]
  REG --> OPS["NmapScanOperation<br/>SystemPingOperation<br/>IControlOperation"]
  OPS -->|"RunNmapScanInput"| RUN["NmapRunService<br/>INmapRunService"]
  RUN --> NM["INmapService"]
  RUN --> PARSE["INmapReportParser"]
  RUN --> HIST["INmapHistoryService"]
  SES -->|"impactUi: true"| BUS["OperationUiBus<br/>IOperationUiBus"]
  BUS -.->|"pendiente: adopción visual"| UI["Kiosk UI"]
```

- El codec (`NdjsonCodec`) valida el sobre y devuelve `Result`; nunca lanza.
- `ControlHttpServer` valida `Authorization: Bearer`/`?token=` y delega cada
  línea en el mismo `ControlSession` que TCP. Conserva un solo cliente activo
  (POST o WebSocket): el segundo recibe `409 busy`. `GET /v1/health` queda fuera
  de auth y de la sesión.
- `OperationRegistry` agrupa y ordena el catálogo, y resuelve
  `module`/`action` a una `IControlOperation`.
- Una conexión procesa **una operación a la vez**; otra `execute` con `id`
  distinto recibe `busy`. Un segundo escaneo Nmap también responde `busy`
  desde `NmapRunService`.
- `NmapRunService` corre headless: inicia el proceso, transmite líneas,
  parsea el XML, guarda el historial con `origin: "remote"` y devuelve el
  resumen. No toca la UI.
- `impactUi: false` (default) no publica nada en el bus. `impactUi: true`
  publica `started`, `output` y `finished` en `IOperationUiBus`. Hoy el bus
  existe y registra la operación; la adopción visual completa (navegar y
  mostrar el progreso en la pantalla correspondiente) sigue pendiente.

## Mensajes

```mermaid
flowchart TD
  START([Línea NDJSON]) --> DEC{"NdjsonCodec<br/>decodeLine"}
  DEC -->|Failure| E1["error: invalid_message / invalid_json /<br/>unsupported_protocol"]
  DEC -->|Success| TYPE{"type"}

  TYPE -->|hello| H["hello<br/>protocol, version, device, modules"]
  TYPE -->|catalog| C["catalog<br/>modules → actions → arguments"]
  TYPE -->|ping| P["pong"]
  TYPE -->|execute| EX["_handleExecute"]
  TYPE -->|cancel| CAN["_handleCancel"]
  TYPE -->|otro| E1

  EX --> FIND{"registry.find<br/>module/action"}
  FIND -->|null| E2["error: not_found"]
  FIND -->|operation| BUSY{"¿operación activa?"}
  BUSY -->|sí| E3["error: busy"]
  BUSY -->|no| ACC["accepted"]
  ACC --> IMP{"impactUi"}
  IMP -->|true| BUS1["bus: started"]
  IMP -->|false| RUN
  BUS1 --> RUN["operation.execute(context)"]
  RUN --> OUT["output / progress<br/>(cero o más)"]
  OUT --> PUB["bus: output (si impactUi)"]
  PUB --> RES{"Result"}
  RES -->|Success| OK["result: status ok, exitCode, data"]
  RES -->|Failure| ERR["error: code, message"]
  OK --> FIN["bus: finished (si impactUi)"]
  ERR --> FIN

  CAN --> TGT{"target == id activo"}
  TGT -->|sí| STOP["operation.cancel()<br/>cancelled"]
  TGT -->|no| E4["error: not_found"]
```

## Operaciones

| Acción | Implementación | Efecto |
|---|---|---|
| `nmap.scan` | `NmapScanOperation` | Construye el comando con `INmapCommandBuilder`, ejecuta `INmapRunService`, emite stdout en vivo y responde `{hosts, exitCode, timedOut}` |
| `system.ping` | `SystemPingOperation` | `ping -c <count> 127.0.0.1` vía `IProcessRunner`; emite stdout/stderr y el exit code |

`nmap.scan` aplica un guardarraíl de **inactividad**: si nmap no emite salida
durante 2 min (0..10 configurable en la UI local; 0 lo deshabilita), se envía
SIGINT y, si el proceso no termina en 5 s, SIGKILL. Se conserva el reporte
parcial y la respuesta trae `timedOut: true` junto con los `hosts`/`exitCode` de
ese reporte. `--stats-every` no emite nada cuando stdout está en un pipe
(verificado); el latido lo da `-v`, la verbosidad por defecto. El argumento
remoto para elegir el límite (`timeoutMinutes`) todavía no existe: queda como
deuda documentada.

El catálogo v1 se publica automáticamente desde el registro: agregar una nueva
`IControlOperation` al `OperationRegistry` la expone en `catalog` y `hello`.

> **Alcance de campo:** este catálogo v1 es un subconjunto. La meta es exponer
> **todas** las funciones de la app por control remoto. Ver
> [`../../deployment.md`](../../deployment.md).

## Estados

Servidor TCP headless:

```mermaid
stateDiagram-v2
  [*] --> Stopped
  Stopped --> Running: start() bind OK
  Stopped --> Failed: start() bind falla
  Failed --> [*]: la app sigue
  Running --> Running: clientes NDJSON
  Running --> Stopped: stop()
```

Listener HTTP/WS (opt-in):

```mermaid
stateDiagram-v2
  [*] --> Disabled: default
  Disabled --> Starting: Ajustes → aplicar (enabled)
  Starting --> Running: bind HTTP/HTTPS OK
  Starting --> Failed: bind o certificado falla
  Failed --> Starting: reintentar desde Ajustes
  Running --> Stopped: switch API por WiFi off
  Running --> Running: un cliente POST o WebSocket
  Running --> Starting: cambiar HTTPS / token
  Stopped --> Starting: volver a activar
  Disabled --> [*]
```

Por sesión (TCP, HTTP POST o WebSocket):

```mermaid
stateDiagram-v2
  [*] --> Idle
  Idle --> Busy: execute aceptada
  Busy --> Idle: result / error
  Busy --> Idle: cancel
  Idle --> [*]: socket cerrado
  Busy --> [*]: socket cerrado (cancel implícito)
```

## Errores

| Falla | Representación | Respuesta |
|---|---|---|
| Línea vacía / JSON roto / sobre inválido | `InvalidOperation` | `error` con `invalid_message` o similar |
| `v` distinto de 1 | `InvalidOperation('unsupported_protocol')` | `error` |
| Acción inexistente | `NotFound('not_found')` | `error: not_found` |
| Operación activa en la sesión | `CouldNotExecute('busy')` | `error: busy` |
| Argumento inválido | `InvalidOperation('invalid_argument:…')` | `error` |
| Fallo de proceso o de parseo | `CouldNotExecute` / `UnexpectedError` | `error: could_not_execute` / `unexpected` |
| Bind del puerto TCP | `StartControlServerFailed` | Log `control_api.start_failed`; la app sigue |
| Excepción inesperada al arrancar TCP | — | Log `control_api.bootstrap_failed`; se traga |
| Token ausente/incorrecto (HTTP/WS) | `401` + `unauthorized` | `{"type":"error","code":"unauthorized"}` |
| Segundo cliente HTTP/WS | `409` + `busy` | línea NDJSON `{"type":"error","code":"busy"}` |
| Ruta o método desconocido | `404` + `not_found` | JSON/NDJSON `not_found` |
| Bind o certificado HTTP/WS | `StartControlHttpFailed(CouldNotExecute('control_http_start_failed' / 'tls_certificate_failed'))` | `RemoteApiStatusFailed` → `DdAlert` en Ajustes; log `control_api.remote_start_failed` |

## Alcance actual y pendientes

- **Base v1**: loopback + Bluetooth con emparejamiento; `impactUi` publica en el
  bus pero la UI todavía no adopta visualmente la operación.
- **WiFi/HTTP/WS (implementado)**: listener opt-in en `0.0.0.0:8766`/`8767`,
  token CSPRNG, HTTPS autofirmado y QR de pareo.
- **Pendiente**: adopción visual completa del bus en el kiosk y catálogo total
  de funciones.
- **Campo**: pareo **bajo demanda** (`dry-devil-pairing`), sin agente permanente;
  la app Android **no autoconecta**. Ver
  [`../../deployment.md`](../../deployment.md) y
  [`../wifi-hotspot/overview.md`](../wifi-hotspot/overview.md).

## Persistencia

No hay caja Hive propia de la control API. El historial de Nmap ya existente
registra el escaneo remoto con `origin: "remote"`. La configuración del listener
HTTP/WS (habilitado, HTTPS, auth, token y puertos) se guarda en la caja de
Ajustes; ver [`../settings/data-model.md`](../settings/data-model.md).
