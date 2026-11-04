# Feature: control API (v1)

## Objetivo

Exponer las operaciones de Dry Devil a otro dispositivo mediante un protocolo
NDJSON único, con dos transportes: Bluetooth SPP (byte de modo `0x01`) y TCP
local en `127.0.0.1:8765`. El servidor corre en un binario Dart **headless**
(`dry-devil-control.service`, `tool/control/main.dart`) y solo atiende
operaciones del catálogo; no expone shell ni depende de X/Flutter.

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
y el kiosk sigue. En v2 el servidor embebido se retira y la app consume el bus
del servicio headless para `impactUi`.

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

## Cadena de capas

```mermaid
flowchart LR
  CL["Cliente<br/>Android / script"] -->|"BT: modo 0x01"| BT["scripts/bt/btshell.py<br/>puente TCP"]
  CL -->|"TCP NDJSON"| SRV
  BT -->|"127.0.0.1:8765"| SRV
  SRV["ControlServer<br/>IControlServer"] -->|"catalog() / find()"| REG["OperationRegistry<br/>IOperationRegistry"]
  REG --> OPS["NmapScanOperation<br/>SystemPingOperation<br/>IControlOperation"]
  OPS -->|"RunNmapScanInput"| RUN["NmapRunService<br/>INmapRunService"]
  RUN --> NM["INmapService"]
  RUN --> PARSE["INmapReportParser"]
  RUN --> HIST["INmapHistoryService"]
  SRV -->|"impactUi: true"| BUS["OperationUiBus<br/>IOperationUiBus"]
  BUS -.->|"v2: adopción visual"| UI["Kiosk UI"]
```

- El codec (`NdjsonCodec`) valida el sobre y devuelve `Result`; nunca lanza.
- `OperationRegistry` agrupa y ordena el catálogo, y resuelve
  `module`/`action` a una `IControlOperation`.
- Una conexión procesa **una operación a la vez**; otra `execute` con `id`
  distinto recibe `busy`. Un segundo escaneo Nmap también responde `busy`
  desde `NmapRunService`.
- `NmapRunService` corre headless: inicia el proceso, transmite líneas,
  parsea el XML, guarda el historial con `origin: "remote"` y devuelve el
  resumen. No toca la UI.
- `impactUi: false` (default) no publica nada en el bus. `impactUi: true`
  publica `started`, `output` y `finished` en `IOperationUiBus`. En **v1 el
  bus existe y registra la operación; la adopción visual completa (navegar y
  mostrar el progreso en la pantalla correspondiente) es v2**.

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
| `nmap.scan` | `NmapScanOperation` | Construye el comando con `INmapCommandBuilder`, ejecuta `INmapRunService`, emite stdout en vivo y responde `{hosts, exitCode}` |
| `system.ping` | `SystemPingOperation` | `ping -c <count> 127.0.0.1` vía `IProcessRunner`; emite stdout/stderr y el exit code |

El catálogo v1 se publica automáticamente desde el registro: agregar una nueva
`IControlOperation` al `OperationRegistry` la expone en `catalog` y `hello`.

> **Alcance de campo:** este catálogo v1 es un subconjunto. La meta es exponer
> **todas** las funciones de la app por control remoto. Ver
> [`../field-ready/overview.md`](../field-ready/overview.md).

## Estados

```mermaid
stateDiagram-v2
  [*] --> Stopped
  Stopped --> Running: start() bind OK
  Stopped --> Failed: start() bind falla
  Failed --> [*]: la app sigue
  Running --> Running: clientes NDJSON
  Running --> Stopped: stop()
```

Por conexión:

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
| Operación activa en la conexión | `CouldNotExecute('busy')` | `error: busy` |
| Argumento inválido | `InvalidOperation('invalid_argument:…')` | `error` |
| Fallo de proceso o de parseo | `CouldNotExecute` / `UnexpectedError` | `error: could_not_execute` / `unexpected` |
| Bind del puerto | `StartControlServerFailed` | Log `control_api.start_failed`; la app sigue |
| Excepción inesperada al arrancar | — | Log `control_api.bootstrap_failed`; se traga |

## v1 vs v2

- **v1**: loopback + Bluetooth con emparejamiento; `impactUi` publica en el
  bus pero la UI todavía no adopta visualmente la operación; sin token.
- **v2**: Wi-Fi/Ethernet con token (`/etc/dry-devil/control.token`) y bind
  explícito en `0.0.0.0`, y adopción visual completa del bus en el kiosk.
- **Campo**: pareo **bajo demanda** (`dry-devil-pairing`), sin agente permanente;
  la app Android **no autoconecta**. Ver
  [`../field-ready/overview.md`](../field-ready/overview.md).

## Persistencia

No hay caja Hive propia. El historial de Nmap ya existente registra el escaneo
remoto con `origin: "remote"`; la control API no crea un modelo de datos
nuevo.
