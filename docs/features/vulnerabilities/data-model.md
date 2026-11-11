# Feature: Vulnerabilidades — modelo de datos (Hive)

Las corridas terminadas se guardan en la caja Hive **`vulnerability_scans`**.
La clave es el `id` del registro y el valor es un mapa JSON-like de
`VulnScanRecord` con `schemaVersion: 1`.

```mermaid
erDiagram
  VULNERABILITY_SCANS ||--o{ VULN_SCAN_RECORD : contains
  VULN_SCAN_RECORD ||--o{ VULN_FINDING : findings

  VULN_SCAN_RECORD {
    int schemaVersion "1"
    string id PK
    string tool "nmapVuln|nmapVulners|openVas|metasploit|nmapNse"
    string target "IPv4 en texto"
    string startedAt "ISO-8601 UTC"
    string finishedAt "ISO-8601 UTC, opcional"
    string outcome "completed|failed|cancelled|blocked"
    string logExcerpt "opcional, sanitizado y truncado"
    string authorizationConfirmedAt "ISO-8601 UTC, opcional"
  }

  VULN_FINDING {
    string host
    int port "opcional"
    string protocol "opcional"
    string scriptId
    string title
    string severity "critical|high|medium|low|none|unknown"
    string cves "lista de CVE-YYYY-NNNN"
    string details "salida recortada"
  }
```

## Documento `VulnScanRecord`

| Campo | Tipo | Notas |
|---|---|---|
| `schemaVersion` | int | Versión del formato; hoy `1`. |
| `id` | string | Clave de la caja. |
| `tool` | string | Identificador estable de la herramienta usada. |
| `target` | string | IPv4 (`VulnTarget.toNmapText()`). |
| `startedAt` | ISO-8601 | Inicio real de la corrida. |
| `finishedAt` | ISO-8601? | `null` mientras corre o si se cortó. |
| `outcome` | string | `completed`, `failed`, `cancelled` o `blocked`. |
| `findings` | list\<map\> | `VulnFinding` serializado; se omiten los inválidos al leer. |
| `logExcerpt` | string? | Cola del log ya sanitizada y truncada. |
| `authorizationConfirmedAt` | ISO-8601? | Momento en que el operador confirmó la autorización. |

## Acceso

- `VulnRepository` (con un `HiveVulnStore` como integración) abre
  `Box<dynamic>` de forma perezosa, nunca la UI ni el cubit.
- Sin adapters: se guardan mapas JSON-like y `fromMap` tolera campos faltantes o
  de tipo distinto (severidad y outcome desconocidos caen a `unknown`/`failed`).
- Escritura única al terminar la corrida; los `findings` se deduplican por
  `VulnFinding.key` (`host|port|scriptId|title`).
- No se guardan credenciales ni payloads de explotación; los documentos pueden
  contener IPs y salidas de herramientas sensibles, así que no se exportan.

## Seed de Nmap

El `VulnScanSeed` que precarga la auditoría desde un host de Nmap **no se
persiste**: vive solo en `VulnerabilitiesState` mientras el operador está en la
feature. Los hallazgos y webs de la corrida sí se guardan en
`vulnerability_scans`. Persistir el origen (hostname, puertos, perfil) requiere
una migración tolerante de `schemaVersion`; está anotado como deuda técnica.
