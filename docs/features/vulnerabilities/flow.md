# Feature: Vulnerabilidades

Auditoría de vulnerabilidades en **dos pasos**: detección y explotación. La
detección es un **plan configurable por pasos** que va de lo liviano a lo
pesado: Naabu, sondeo HTTP/HTTPS, Nuclei, Nikto, Wapiti, Nmap NSE/vulners y
OpenVAS al final. La explotación sigue siendo Metasploit o Nmap NSE.

Uso exclusivo en redes propias o bajo autorización escrita.

## Flujo de usuario

1. El operador elige el objetivo IPv4 con `DdNumberSpinner`.
2. Configura el **plan de detección**:
   - herramientas incluidas y su orden;
   - puertos de escaneo (`1-10000`, `80,443,8080`, etc.);
   - puertos web y si se prueba HTTPS.
3. Pulsa **Escanear plan**. Cada herramienta se ejecuta como un paso con su
   estado, consola y resultado. Una herramienta no instalada se omite y muestra
   su pista de instalación.
4. Al terminar se muestran:
   - **hallazgos** agrupados por host y ordenados por severidad;
   - **páginas web** locales (Apache, Tomcat, nginx, etc.) con URL, estado HTTP,
     cabecera `Server`, título y herramienta que las descubrió;
   - **puertos abiertos** descubiertos por Naabu/Nmap.
5. **Paso 2 · Explotación**: elige un hallazgo, recibe `ExploitCandidate` y
   ejecuta el módulo/script con confirmación explícita.
6. La corrida se guarda en Hive (`vulnerability_scans`) con hallazgos y webs.

SQLMap y los ataques de inyección no forman parte de este módulo: quedan para
un módulo de explotación web separado.

## Herramientas del plan

| Herramienta | Entrada | Salida | Notas |
|---|---|---|---|
| **Naabu** | IP + puertos | JSONL de puertos | Rápido; alimenta el sondeo web |
| **Descubrir webs** | IP + puertos web/abiertos | `VulnWebPage` + hallazgo informativo | Paso interno Dart; no requiere software |
| **Nuclei** | URLs descubiertas | JSONL de plantillas | CVEs, exposiciones, misconfigurations, default-logins |
| **Nikto** | Una URL por ejecución | JSON | Servidores web, ficheros y cabeceras |
| **Wapiti** | Una URL por ejecución | JSON | DAST web: SQLi, XSS, etc. |
| **Nmap NSE/vulners** | IP + puertos | XML | Flujo histórico de scripts NSE |
| **OpenVAS** | IP | Reporte del bridge | Último paso, remoto |

El contexto se encadena: Naabu deja `openPorts`; el sondeo web deja `webUrls`;
Nuclei/Nikto/Wapiti consumen esas URLs. Si el sondeo web no está en el plan,
las URLs se generan con los puertos web configurados.

## Cadena

```mermaid
flowchart LR
  C[VulnDetectionStep] -->|BlocBuilder| CU[VulnerabilitiesCubit]
  CU -->|runStep| S[VulnScanService]
  S -->|Naabu/Nuclei/Nikto/Wapiti/Nmap| CLI[VulnCliStepRunner]
  S -->|HTTP/HTTPS| WP[VulnWebProbe]
  S -->|OpenVAS| OV[OpenVasDetectionRunner]
  CLI --> P[IProcessRunner]
  CLI --> OP[VulnOutputParser]
  WP --> OP
  OV -->|preParsedFindings| S
  OP --> CU
  CU --> H[(Hive vulnerability_scans)]
```

## Plan y estado

`VulnerabilitiesState` conserva:

- `detectionPlan`: herramientas y orden;
- `detectionSteps`: estado, logs y `VulnScanResult` por paso;
- `activeDetectionStepIndex`;
- `findings`, `webPages`, `openPorts` agregados;
- `scanPortsText`, `webPortsText`, `probeHttps`.

`VulnScanResult.merge` deduplica hallazgos por `VulnFinding.key`, webs por URL y
puertos por número. `VulnDetectionPipeline` muestra los pasos y la consola del
paso activo.

## OpenVAS

Cuando el paso es **OpenVAS**, `VulnScanService` delega en
`OpenVasDetectionRunner`, que habla con el bridge HTTP (`GET`/`POST
/api/scans`) del endpoint persistido en Ajustes.

- **Bridge**: `start(endpoint, target)` crea el scan y devuelve un
  `VulnRunSession` vivo.
- **Polling**: cada 3 s consulta estado/progreso; tolera hasta 3 fallos
  consecutivos y tiene un tope total de 60 min. `stop()` cancela el scan remoto
  de forma idempotente.
- **`preParsedFindings`**: la sesión deja `reportXml` en `null` y entrega los
  hallazgos ya mapeados a `VulnFinding`.
- Si el feed NVT no está listo, el bridge responde `409 feeds_not_ready` y la
  UI muestra el error normalizado. La autorización se confirma igual que con
  Nmap/Metasploit.

## Estados

```mermaid
stateDiagram-v2
  [*] --> Initial
  Initial --> Ready: objetivo válido + al menos una herramienta disponible
  Ready --> Detecting: ▶ Escanear plan
  Detecting --> Detecting: siguiente paso
  Detecting --> Findings: todos los pasos terminales
  Detecting --> Cancelled: stopDetection()
  Findings --> Exploiting: ▶ Paso 2
  Exploiting --> Exploited: completed
  Exploiting --> Failed: fallo de proceso
  Exploiting --> Cancelled: stop()
  Failed --> Ready: reintentar
  Cancelled --> Ready: reintentar
```

Estados de un paso: `pending`, `running`, `completed`, `failed`, `skipped`,
`notInstalled`.

## Errores

| Falla | AppError | UI |
|---|---|---|
| Herramienta no disponible | `CouldNotExecute('herramienta no disponible')` | paso `notInstalled` + pista de instalación |
| Puertos inválidos | mensaje de estado (`parsePortList` vacío) | `DdAlert` y no inicia |
| Sin ruta de salida | `InvalidOperation('vuln_output_path_missing')` | paso fallido con detalle |
| Autorización no confirmada | `InvalidOperation('autorización no confirmada')` | aviso; no inicia el paso |
| Cancelado por el operador | no es error (`cancelled`) | paso `skipped`; conserva logs |
| Fallo del proceso (exit ≠ 0) | `CouldNotExecute('salida <code>')` | paso fallido + reintentar |
| Timeout del proceso | `CouldNotExecute('tiempo agotado')` | paso fallido + reintentar |

Toda línea de salida se sanitiza y se trunca antes de mostrarse o persistirse.
