# Feature: OpenVAS (MVP fase 2, sin tests)

Servidor Greenbone Community Edition en un host de laboratorio y un **bridge
HTTP** que Dry Devil consume en `:9391`. Sin GSA: no hay UI web de Greenbone.
Uso exclusivo en redes propias o bajo autorización escrita.

## Flujo

```mermaid
flowchart LR
  APP[Cliente Dry Devil] -->|HTTP JSON| BR[bridge :9391]
  BR -->|GMP Unix socket| GVMD[gvmd]
  GVMD --> OSPD[ospd-openvas]
  OSPD --> OVD[openvasd + notus]
  OSPD -->|scan| T[(target autorizado)]
  BR -->|GET /api/scans/:id| POLL[estado/progreso]
  BR -->|GET /report| REP[findings normalizados]
```

## Arquitectura dentro de Dry Devil

El mismo `IGvmBridgeClient` sirve a la configuración (Ajustes) y a la detección
(módulo Vulnerabilidades). El runtime local se controla con Docker Compose; el
endpoint elegido se guarda en `AppSettings` y se reutiliza en cada scan.

```mermaid
flowchart LR
  subgraph Ajustes
    SEC[OpenVasSettingsSection] --> CU[OpenVasSettingsCubit]
  end
  CU --> SVC[IOpenVasRuntimeService]
  SVC --> RUNT[IDockerComposeRuntime]
  SVC --> PROBE[IOpenVasRequirementsProbe]
  SVC --> DISC[IGvmServerDiscovery]
  SVC --> EPS[IOpenVasEndpointSource]
  SVC --> BC[IGvmBridgeClient]
  RUNT -->|docker compose| DC[(compose local)]
  DC --> BRIDGE[bridge :9391]
  PROBE -->|docker, compose, arch, RAM, disco, puerto| SVC
  DISC -->|TCP /24 + loopback| LAN[bridges de la LAN]
  EPS -->|host, port, mode| SET[(AppSettings Hive)]
  BC -->|GET /health| BRIDGE
  BC -->|GET /health| LAN

  subgraph Detección
    VU[VulnerabilitiesCubit] --> VS[IVulnScanService]
    VS --> RUN[OpenVasDetectionRunner]
    RUN --> BC
    RUN -->|preParsedFindings| VS
  end
```

### Descubrimiento y endpoint

```mermaid
sequenceDiagram
  participant U as Operador
  participant C as OpenVasSettingsCubit
  participant S as OpenVasRuntimeService
  participant D as GvmServerDiscovery
  participant E as OpenVasEndpointSource
  U->>C: Abrir Ajustes → init()
  C->>S: snapshot()
  S->>S: requirements + compose + endpoint
  S-->>C: OpenVasRuntimeSnapshot
  C-->>U: requisitos y estado del compose
  U->>C: Descubrir
  C->>S: discover()
  S->>D: discover()
  D-->>S: [loopback, hosts /24]
  S-->>C: lista de GvmServer
  U->>C: Usar servidor
  C->>S: selectEndpoint(OpenVasEndpoint)
  S->>E: save(endpoint)
  E-->>S: Result<void>
  S-->>C: snapshot nuevo
```

El descubrimiento usa la interfaz IPv4 privada por defecto (o la primera
privada), sondea `127.0.0.1:9391` y los 254 hosts de su /24 con connect TCP
acotado, y valida cada candidato con `/health`. No sale de RFC1918. El endpoint
persistido solo guarda `host`, `port` y `mode`; el bridge no usa autenticación,
así que **no hay secretos** en `AppSettings`.

### Detección

```mermaid
sequenceDiagram
  participant C as VulnerabilitiesCubit
  participant V as VulnScanService
  participant R as OpenVasDetectionRunner
  participant B as Bridge :9391
  participant H as Hive vulnerability_scans
  C->>V: detect(openvas, target)
  V->>R: start(endpoint, target)
  R->>B: POST /api/scans
  B-->>R: 202 {scanId, reportId}
  R-->>C: VulnRunSession(preParsedFindings, progress)
  loop cada 3 s
    R->>B: GET /api/scans/{id}
    B-->>R: {status, progress}
    R-->>C: progreso/log
  end
  R->>B: GET /api/scans/{id}/report
  B-->>R: findings normalizados
  R->>R: GvmFindingMapper → VulnFinding
  R-->>V: preParsedFindings
  V-->>C: findings
  V->>H: guardar corrida
```

## Secuencia de un scan

```mermaid
sequenceDiagram
  participant C as Cliente
  participant B as Bridge
  participant G as gvmd
  C->>B: POST /api/scans {target}
  B->>G: get_feeds (ready?)
  alt feeds no listos
    B-->>C: 409 feeds_not_ready
  else listos
    B->>G: create_target
    B->>G: create_task
    B->>G: start_task
    B-->>C: 202 {scanId, reportId, targetId}
  end
  loop polling
    C->>B: GET /api/scans/{id}
    B->>G: get_task
    B-->>C: {status, progress, reportId?}
  end
  C->>B: GET /api/scans/{id}/report
  alt no terminó
    B-->>C: 409 report_not_ready
  else terminó
    B->>G: get_report(details, ignore_pagination)
    B-->>C: {finished:true, findings[]}
  end
```

## Estados del scan

```mermaid
stateDiagram-v2
  [*] --> Running: 202 start_task
  Running --> Running: progress < 100
  Running --> Done: status done
  Running --> Stopped: POST /cancel
  Running --> Interrupted: fallo del scanner
  Done --> [*]: GET /report
  Stopped --> [*]: GET /report (parcial)
  Interrupted --> [*]
```

## Estados del runtime local (Ajustes)

```mermaid
stateDiagram-v2
  [*] --> NoInstalado: sin compose extraído
  NoInstalado --> Detenido: install() (pull + up)
  Detenido --> Corriendo: start()
  Corriendo --> Detenido: stop()
  Corriendo --> FeedsSincronizando: health.feedsReady = false
  FeedsSincronizando --> Corriendo: health.feedsReady = true
  NoInstalado --> Error: Docker/Compose ausente o fallo de pull
  Detenido --> Error: fallo de up/stop
  Corriendo --> Error: gvmd unreachable / bridge caído
  Error --> Detenido: reintentar refresh()
```

| Estado | Señal en `OpenVasRuntimeSnapshot` |
|---|---|
| No instalado | `compose.projectPresent == false` o Docker/Compose ausentes |
| Detenido | `projectPresent == true` y `compose.running == false` |
| Corriendo | `compose.running == true` y `health.gvmd == 'ok'` con `feedsReady == true` |
| Feeds sincronizando | `compose.running == true` y `health.feedsReady == false` |
| Error | `health == null` con el proyecto arriba, o `error` del último comando |

`install()` hace `pull` + `up` y **no espera** al feed: el primer arranque tarda
20–45 min. Mientras tanto `POST /api/scans` responde `409 feeds_not_ready`.

## Errores

| Falla | HTTP | Código |
|---|---|---|
| Target inválido | `400` | `invalid_target` |
| Feeds no listos | `409` | `feeds_not_ready` |
| Scan inexistente | `404` | `not_found` |
| Reporte no listo | `409` | `report_not_ready` |
| gvmd caído | `503` (health) / `502` | `unreachable` / `gmp_error` |
| Credenciales GMP | `503` (health) | `auth_failed` |
| Cuerpo > 4 KB | `413` | `body_too_large` |
| Método incorrecto | `405` | `method_not_allowed` |

`GET /live` no toca gvmd y siempre responde `200`; se usa para el healthcheck
del contenedor. `GET /health` puede dar `503` con `feedsReady:false` mientras
se descarga el feed, sin que el bridge esté caído.
