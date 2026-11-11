# Feature: Vulnerabilidades

Auditoría de vulnerabilidades en **dos pasos**: detección y explotación. La
detección es un **plan configurable por pasos** que va de lo liviano a lo
pesado: Naabu, sondeo HTTP/HTTPS, Nuclei, Nikto, Wapiti, Nmap NSE/vulners y
OpenVAS al final. La explotación sigue siendo Metasploit o Nmap NSE.

Uso exclusivo en redes propias o bajo autorización escrita.

## Integración con el descubrimiento de Nmap

Cada host descubierto por Nmap tiene la acción **Auditar vulnerabilidades** en
su detalle, también desde el historial de escaneos guardados. La acción:

1. Pide confirmación con IPv4, hostname, puertos abiertos, puertos web y
   hallazgos NSE ya conocidos.
2. Precarga el objetivo, los puertos, las webs, HTTPS y el perfil **Profundo**.
3. Conserva los hallazgos NSE de Nmap como hallazgos iniciales.
4. **No inicia el escaneo**: el operador revisa el plan y pulsa **Escanear
   plan**.

El contexto que viaja entre módulos es un `VulnScanSeed` mínimo (IPv4,
hostname, puertos TCP, puertos web, TLS y hallazgos). No se guarda el
`NmapHost` completo en el estado de Vulnerabilidades.

Si faltan Nuclei, Naabu, Nikto, Wapiti o SearchSploit, el Home permite
descargarlas una por una desde **Software requerido → Herramientas de
auditoría** sin salir de la app.

Si el host no tiene IPv4, el panel sigue siendo accesible pero la acción avisa
que la auditoría no está disponible. La deuda de IPv6/hostnames está en
[`technical-debt.md`](technical-debt.md).

## Perfiles de auditoría

El paso de detección ofrece perfiles que rellenan el plan; después el operador
puede editarlo a mano. Cuando el plan se edita, el estado pasa a
**Personalizado**, pero si venía del perfil profundo conserva los comandos
ampliados (Nuclei con todas las severidades y Nmap `vuln,vulners`).

| Perfil | Plan inicial |
|---|---|
| **Rápido** | Nuclei y Nmap NSE sobre los puertos conocidos. |
| **Web** | Sondeo web, Nuclei, Nikto y Wapiti. |
| **Profundo** | Sondeo web, Nuclei con todas las severidades, Nikto, Wapiti y Nmap `vuln,vulners` sobre los puertos abiertos. |
| **OpenVAS** | Solo OpenVAS, si está configurado. |

Reglas del perfil profundo:

- Si Nmap ya aportó puertos abiertos, **Naabu se omite**.
- Si no hay servicios web, se omite el escaneo web y se avisa.
- Nuclei usa `critical,high,medium,low,info` y límites de ritmo para la Pi.
- Nmap unifica `vuln` y `vulners` en un solo paso.
- OpenVAS no se activa por defecto.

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
| **Nuclei** | URLs descubiertas | JSONL de plantillas | En perfil profundo usa todas las severidades y límite de ritmo |
| **Nikto** | Una URL por ejecución | JSON | Servidores web, ficheros y cabeceras |
| **Wapiti** | Una URL por ejecución | JSON | DAST web: SQLi, XSS, etc. |
| **Nmap NSE/vulners** | IP + puertos | XML | En perfil profundo ejecuta `vuln,vulners` en un solo paso |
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
- `profile` y `seed`: perfil activo y contexto recibido desde Nmap;
- `detectionSteps`: estado, logs y `VulnScanResult` por paso;
- `activeDetectionStepIndex`;
- `findings`, `webPages`, `openPorts` agregados;
- `scanPortsText`, `webPortsText`, `probeHttps`.

Al iniciar la detección, el agregado se siembra con los hallazgos NSE, puertos
abiertos y webs conocidas del seed. El sondeo web y los pasos posteriores usan
esos puertos reales en vez de empezar de cero.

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

## Deuda técnica

La descarga de herramientas desde Inicio, el camino remoto SDUI/API, IPv6,
UDP, la cobertura autenticada y la persistencia del seed están documentados en
[`technical-debt.md`](technical-debt.md).
