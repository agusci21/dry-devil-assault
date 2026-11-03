# Feature: OpenVAS — modelo de datos (MVP)

El bridge **no persiste** nada: mantiene un registro en memoria por scan y
devuelve los findings normalizados. Dry Devil persiste solo el **endpoint
elegido** (dentro de `AppSettings`) y las corridas con hallazgos en la caja
`vulnerability_scans` del módulo Vulnerabilidades. **No se abre ninguna caja
Hive nueva para OpenVAS.**

## Registro en memoria del bridge

```mermaid
erDiagram
  BRIDGE_STORE ||--o{ SCAN_RECORD : "scanId →"
  SCAN_RECORD ||--o| REPORT : "reportId"

  SCAN_RECORD {
    string scanId PK "task id de gvmd"
    string targetId "target id de gvmd"
    string reportId "puede ser null al inicio"
    string name "dd-<target>-<ns>"
    string target "IPv4 o hostname validado"
  }
```

Se pierde al reiniciar el bridge. `GET /api/scans/{id}` consulta gvmd y sigue
funcionando; `DELETE` puede no conocer el `targetId` tras un reinicio.

## Finding normalizado (respuesta HTTP)

```mermaid
erDiagram
  REPORT ||--o{ FINDING : findings

  REPORT {
    bool finished "true"
  }

  FINDING {
    string host
    int port "null si general"
    string protocol "tcp|udp|null"
    string nvtOid
    string title
    float severity "0.0–10.0"
    string cves "CVE-YYYY-NNNN únicos"
    string details "descripción, truncada"
    string solution "solución, truncada"
  }
```

## Reglas de mapeo

| Origen GMP | Destino | Nota |
|---|---|---|
| `<result>` | `FINDING` | se deduplica por `host|port|protocol|nvtOid|title` |
| `<result><host>` | `host` | si falta, `""` |
| `<port>443/tcp</port>` | `port` + `protocol` | `general/tcp` → `port:null` |
| `<nvt oid="...">` | `nvtOid` | |
| `<name>` | `title` | fallback al nombre del NVT |
| `<severity>` | `severity` | float, clamp `0–10`; inválido → `0.0` |
| `<ref type="cve">` | `cves` | únicos, en mayúsculas |
| `<description>` | `details` | truncado a 8000 caracteres |
| `<solution>` | `solution` | truncado a 8000 caracteres |

Los findings se ordenan por severidad descendente y luego por host. Las
respuestas no incluyen credenciales ni configuración del scanner.

## Entidades de la app

```mermaid
erDiagram
  APP_SETTINGS ||--o| OPENVAS_ENDPOINT : openvasEndpoint
  OPENVAS_ENDPOINT ||--|| GVM_SERVER : reconstruye
  GVM_SERVER ||--o| GVM_HEALTH : health
  GVM_SCAN_SNAPSHOT ||--o| GVM_REPORT_FINDING : reportId
  GVM_REPORT_FINDING ||--|| VULN_FINDING : GvmFindingMapper

  APP_SETTINGS {
    map openvasEndpoint "host, port, mode"
  }
  OPENVAS_ENDPOINT {
    string host "IP o hostname del bridge"
    int port "9391 por defecto"
    string mode "local|lan"
  }
  GVM_SERVER {
    string host
    int port "9391"
    string mode "local|lan"
    int latencyMs "opcional"
  }
  GVM_HEALTH {
    string status "ok|degraded"
    string version
    string gvmd "ok|unreachable|auth_failed"
    bool feedsReady
    int activeScans
  }
  GVM_SCAN_SNAPSHOT {
    string scanId
    string status "queued|running|done|stopped|interrupted|failed"
    int progress "0–100"
    string reportId "null hasta terminar"
  }
  GVM_REPORT_FINDING {
    string host
    int port "null si general"
    string protocol "tcp|udp"
    string nvtOid
    string title
    float severity "0–10"
    string cves
    string details
    string solution
  }
```

| Entidad | Rol | Persistida |
|---|---|---|
| `OpenVasEndpoint` | bridge elegido por el operador; `baseUrl = http://host:port` | Sí, dentro de `AppSettings` |
| `GvmServer` | resultado de `discover()`: host, puerto, `mode`, latencia y health | No |
| `GvmHealth` | respuesta de `GET /health` del bridge | No |
| `GvmScanSnapshot` | estado/progreso de un scan (`GET /api/scans/{id}`) | No |
| `GvmReportFinding` | finding crudo del reporte del bridge | No (DTO) |
| `VulnFinding` | finding normalizado del módulo Vulnerabilidades | Sí, en `vulnerability_scans` |
| `OpenVasRuntimeSnapshot` | compose + requisitos + endpoint + health + URL publicada | No |
| `OpenVasRequirement` | chequeo de entorno (`docker`, `compose`, `arch`, `ram`, `disk`, `port`) | No |

### OpenVasEndpoint (persistido en AppSettings)

`AppSettings.toMap()` guarda `openvasEndpoint` como
`{host, port, mode}`. `OpenVasEndpoint.fromMap()` es tolerante: host vacío o
puerto fuera de `1..65535` devuelven `null`; puerto ausente usa `9391` y modo
desconocido cae en `lan`. Al quitar el servidor se usa
`copyWith(clearOpenvasEndpoint: true)`; no queda un documento huérfano.

**No hay secretos.** El bridge no exige autenticación ni TLS y el password GMP
vive solo en el `.env` del servidor (`deploy/openvas`), nunca en la app ni en
Hive.

### OpenVasRuntimeSnapshot y OpenVasRequirement

`OpenVasRuntimeSnapshot` compone `DockerComposeStatus` (docker/compose
instalados, proyecto presente, servicios corriendo), la lista de requisitos, el
endpoint persistido y, solo si el compose está arriba, `GvmHealth` y la URL
publicada. Cada fuente degrada a un valor seguro (`null`, lista vacía o
`_missingCompose`): un fallo parcial no invalida la pantalla.

`OpenVasRequirementLevel` es `ok`, `warn` o `block`. Un `block` (por ejemplo,
Docker no instalado) se muestra como advertencia fuerte, pero **no** deshabilita
la acción: la decisión final es del operador.

### GvmReportFinding → VulnFinding

`GvmFindingMapper` es puro y aplica:

| Origen | Destino | Regla |
|---|---|---|
| `nvtOid` | `scriptId` | vacío → `openvas` |
| `severity` | `VulnSeverity` | ≥9 crítica, ≥7 alta, ≥4 media, >0 baja, 0 informativa |
| `cves` | `cves` | tal cual vienen del bridge (mayúsculas) |
| `details` + `solution` | `details` | concatenados con `Solución:`; tope 2000 caracteres |
| todo el finding | `key` | deduplica por `host|port|scriptId|title` |

Los findings se ordenan por severidad (más grave primero), host, puerto y
título. La persistencia reutiliza la caja existente del módulo de
Vulnerabilidades.

## Persistencia

- `openvasEndpoint` → documento de `AppSettings` (caja de ajustes existente).
- Corridas y hallazgos → `vulnerability_scans` (caja existente).
- No se crea una caja Hive específica de OpenVAS; el bridge tampoco guarda
  estado propio más allá de su memoria en vuelo.

