# Feature: Vulnerabilidades

Auditoría de vulnerabilidades en **dos pasos**: detección (Nmap NSE/vulners u
OpenVAS) y explotación (Metasploit o Nmap NSE) de los hallazgos
encontrados. Uso exclusivo en redes propias o bajo autorización escrita.

## Flujo de usuario

1. El operador elige el objetivo IPv4 con `DdNumberSpinner` y confirma la
   autorización; sin ambos, ▶ queda deshabilitado.
2. **Paso 1 · Detección**: elige la herramienta, ejecuta y revisa los
   `VulnFinding` ordenados por `VulnSeverity.rank`.
3. **Paso 2 · Explotación**: elige un hallazgo, recibe `ExploitCandidate` y
   ejecuta el módulo/script con confirmación explícita.
4. Al terminar, la corrida se guarda en Hive (`vulnerability_scans`).

## Cadena

```mermaid
flowchart LR
  C[VulnComponent] -->|BlocBuilder| CU[VulnCubit]
  CU -->|VulnDetectionInput| DS[VulnDetectionService]
  CU -->|VulnExploitInput| ES[VulnExploitService]
  DS --> DR[IVulnRepository]
  ES --> ER[IVulnRepository]
  DR --> P[IProcessRunner]
  ER --> P
  DR --> H[(Hive vulnerability_scans)]
  ER --> H
```

## Rama OpenVAS

Cuando la herramienta elegida es **OpenVAS**, el paso 1 no usa
`IProcessRunner` ni XML local: `VulnScanService` delega en
`OpenVasDetectionRunner`, que habla con el bridge HTTP (`GET`/`POST
/api/scans`) del endpoint persistido en Ajustes.

```mermaid
flowchart LR
  CU[VulnCubit] -->|VulnDetectionInput openvas| DS[VulnScanService]
  DS --> DR[IVulnScanRepository]
  DS --> OV[OpenVasDetectionRunner]
  OV -->|createScan| BR[Bridge :9391]
  OV -->|poll cada 3 s| BR
  OV -->|report| BR
  OV -->|preParsedFindings| DS
  DS --> CU
  DS --> H[(Hive vulnerability_scans)]
```

- **Bridge**: `OpenVasDetectionRunner.start(endpoint, target)` crea el scan y
  devuelve un `VulnRunSession` vivo.
- **Polling**: cada 3 s consulta estado/progreso; tolera hasta 3 fallos
  consecutivos y tiene un tope total de 60 min. `stop()` cancela el scan remoto
  de forma idempotente.
- **`preParsedFindings`**: la sesión deja `reportXml` en `null` y entrega los
  hallazgos ya mapeados a `VulnFinding`; `VulnScanService` los consume en lugar
  de parsear XML.
- Si el feed NVT no está listo, el bridge responde `409 feeds_not_ready` y la
  UI muestra el error normalizado. La autorización se confirma igual que con
  Nmap/Metasploit.

## Estados

```mermaid
stateDiagram-v2
  [*] --> Initial
  Initial --> Ready: herramienta disponible + autorización
  Ready --> Blocked: herramienta no disponible / falta autorización
  Blocked --> Ready: requisito corregido
  Ready --> Detecting: ▶ Paso 1
  Detecting --> Findings: completed
  Detecting --> Failed: fallo de proceso
  Detecting --> Cancelled: stop()
  Findings --> Exploiting: ▶ Paso 2
  Exploiting --> Exploited: completed
  Exploiting --> Failed: fallo de proceso
  Exploiting --> Cancelled: stop()
  Failed --> Ready: reintentar
  Cancelled --> Ready: reintentar
```

## Errores

| Falla | AppError | UI |
|---|---|---|
| Herramienta no disponible | `CouldNotExecute('herramienta no disponible')` | `DdAlert` + pista de instalación; ▶ deshabilitado |
| Autorización no confirmada | `InvalidOperation('autorización no confirmada')` | aviso; no inicia el paso |
| Cancelado por el operador | no es error (`cancelled`) | vuelve a `Ready` conservando el log |
| Fallo del proceso (exit ≠ 0) | `CouldNotExecute('salida <code>')` | `DdAlert` + reintentar |
| Timeout del proceso | `CouldNotExecute('tiempo agotado')` | `DdAlert` + reintentar |

Toda línea de salida se sanitiza y se trunca antes de mostrarse o persistirse.
