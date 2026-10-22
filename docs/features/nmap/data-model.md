# Feature: Nmap — modelo de datos (Hive)

Los escaneos terminados se guardan en la caja Hive **`nmap_scans`**. La clave es
el `id` del registro (microsegundos de `finishedAt`) y el valor es un documento
JSON-like con el comando, la red, las fechas y el reporte completo.

```mermaid
erDiagram
  NMAP_SCANS ||--o{ NMAP_SCAN_RECORD : contains
  NMAP_SCAN_RECORD ||--o| NMAP_SCAN_REPORT : report
  NMAP_SCAN_REPORT ||--o{ NMAP_HOST : hosts
  NMAP_HOST ||--o{ NMAP_ADDRESS : addresses
  NMAP_HOST ||--o{ NMAP_PORT : ports
  NMAP_PORT ||--o{ NMAP_SCRIPT : scripts
  NMAP_HOST ||--o{ NMAP_OS_MATCH : osMatches
  NMAP_HOST ||--o{ NMAP_HOP : trace
```

## Documento `NmapScanRecord`

| Campo | Tipo | Notas |
|---|---|---|
| `schemaVersion` | int | Versión del formato; hoy `1`. |
| `id` | string | Clave de la caja; microsegundos de `finishedAt`. |
| `command` | string | Comando visible construido por el builder (sin `-oX`). |
| `targets` | list\<string\> | Red/objetivos del escaneo. |
| `outcome` | string | `completed`, `failed` o `cancelled`. |
| `exitCode` | int? | Código de salida de nmap. |
| `startedAt` | ISO-8601 | Inicio real del proceso. |
| `finishedAt` | ISO-8601 | Fin real del proceso. |
| `durationMs` | int | Duración en milisegundos. |
| `savedAt` | ISO-8601 | Momento de escritura en Hive. |
| `report` | map? | Reporte parseado; `null` si no hubo XML válido. |

## Documento del reporte

`report` contiene `commandLine`, `startedAt`, `finishedAt`, `stats` y `hosts`.
Cada host conserva dirección primaria, estado, direcciones (IPv4/IPv6/MAC),
hostnames, motivo, puertos, `extraports`, scripts NSE, coincidencias de SO,
traceroute, uptime, distancia y latencia. Los puertos conservan protocolo,
estado, servicio, producto, versión, `extrainfo`, CPE y scripts. Las
vulnerabilidades y CVEs son **derivadas** en lectura desde los scripts NSE
(`NmapHost.vulnerabilities`), por lo que no añaden campos ni rompen documentos
antiguos.

## Límites y retención

- El XML temporal de nmap **no** se guarda: se lee y se borra.
- El registro Hive se escribe una sola vez al terminar el escaneo.
- Hive se inicializa en el directorio de soporte de la app
  (`getApplicationSupportDirectory`); en tests cae a `Directory.systemTemp`.
- No hay cifrado en reposo ni purga automática todavía. El historial puede
  contener IPs y hostnames sensibles; borrar la caja o añadir retención es una
  decisión de producto pendiente.
- La UI de historial solo lee y muestra; no exporta ni comparte datos.
