# Feature: Hashcat — modelo de datos

## Caja Hive

- Nombre: `hashcat_jobs` (`HiveHashcatJobStore.defaultBoxName`).
- Clave: `id` del job (`dd_<millisecondsSinceEpoch>_<6 hex>`).
- Valor: un mapa JSON-like pequeño con rutas, metadatos, métricas y los
  hallazgos recuperados. Nunca contiene el contenido del diccionario.
- Apertura: perezosa dentro de `HiveHashcatJobStore`, nunca en UI ni cubit.
- `HashcatJob.schemaVersion = 1`. Al leer, una versión no nula distinta de `1`
  descarta el documento; un documento sin `schemaVersion` se acepta y se
  completa con valores seguros. La migración se hará en el repositorio.
- `HashcatJob.fromMap` devuelve `null` si faltan `id` o `hashPath`.

## Documento `HashcatJob`

| Campo | Tipo | Valor por defecto al leer | Notas |
|---|---|---|---|
| `schemaVersion` | int | `1` al escribir | Se rechaza si es no nulo y distinto de `1`. |
| `id` | string | — (obligatorio) | Clave de la caja. |
| `createdAt` | ISO-8601 UTC | época (`1970-01-01T00:00:00Z`) | Creación del job. |
| `updatedAt` | ISO-8601 UTC | `createdAt` | Último cambio persistido. |
| `startedAt` | ISO-8601 UTC? | `null` | Primer arranque real. |
| `finishedAt` | ISO-8601 UTC? | `null` | Fin; `null` mientras corre o está pausado. |
| `targetLabel` | string | `''` | Etiqueta visible del objetivo. |
| `ssid` | string? | `null` | SSID de la captura, si se conoce. |
| `hashPath` | string | — (obligatorio) | Ruta de la captura `.hc22000`/`.22000`; **no se copia**. |
| `hashMode` | int | `0` | `22000` por defecto al crear; override de Avanzado. |
| `profileId` | string | `'balanced'` | `light`, `balanced`, `intense` o `maximum`. |
| `wordlistPath` | string | `''` | Diccionario elegido o `ssid_candidates.txt`. |
| `wordlistSource` | string | `'system'` | `system`, `bundled`, `custom` o `ssid`. |
| `ruleIds` | list\<string\> | `[]` | Ids de `HashcatRuleCatalog`; vacío = sin reglas. |
| `deviceId` | int | `0` | Índice dentro del backend elegido. |
| `deviceName` | string | `''` | Nombre legible del dispositivo. |
| `deviceType` | string | `'other'` | `cpu`, `gpu`, `fpga` u `other`. |
| `autoPauseEnabled` | bool | `false` | Desactivado por defecto. |
| `tempThresholdC` | int | `80` | Aviso visual a 75 °C; pausa al umbral. |
| `status` | string | `'queued'` | `queued`, `running`, `paused`, `pausedThermal`, `completed`, `exhausted`, `stopped` o `failed`. |
| `progressDone` | int | `0` | Candidatos procesados según hashcat. |
| `progressTotal` | int | `0` | Total de candidatos; `0` si aún no se conoce. |
| `recoveredHashes` | int | `0` | Hashes recuperados. |
| `totalHashes` | int | `0` | Hashes objetivo de la captura. |
| `maxTemperatureC` | double? | `null` | Máximo observado. |
| `sessionName` | string | `''` | Sesión nativa de hashcat. |
| `restoreFilePath` | string | `''` | Restore nativo. |
| `potfilePath` | string | `''` | Potfile privado del job. |
| `outfilePath` | string | `''` | Outfile de hashes recuperados. |
| `exitCode` | int? | `null` | Código de salida de hashcat. |
| `error` | string? | `null` | Código legible (`hashcat_exit_<code>`); no guarda stderr crudo. |
| `findings` | list\<map\> | `[]` | Pares `{hash, password}` leídos de potfile/outfile al finalizar. |

### Hallazgos (`HashcatFinding`)

- Cada elemento tiene `hash` (obligatorio) y `password` (string, puede ser
  vacío). Un mapa sin `hash` se descarta.
- **Importante:** los hallazgos se persisten en el documento al terminar el
  job, por lo que la caja contiene contraseñas recuperadas en claro. La UI las
  enmascara con `maskedPassword` por defecto y solo las revela bajo demanda.
  El documento no contiene el diccionario ni credenciales de red.
- `ruleIds` es una lista embebida; un id desconocido se sustituye por
  `HashcatRuleCatalog.fallback` (`basic`) al reconstruir la orden.

## Listado de hashes (proyección derivada)

La vista **Hashes** no tiene caja ni documento propio. `HashcatHashCatalog.build`
(dominio, puro) proyecta en memoria las capturas y sus intentos a partir de dos
entradas ya existentes; no escribe Hive ni crea un schema nuevo.

| Entrada | Origen | Persistida |
|---|---|---|
| `sources` | Seed `HashcatLaunchData` (`id = launch`) + `HandshakeRecord` del historial (`IHandshakeHistoryService.load`) | El handshake sí; el seed es contexto de navegación |
| `jobs` | `HashcatJob` de `hashcat_jobs` (`IHashcatService.loadJobs`) + el job en pantalla (`HashcatState.job`) | Sí (la copia en pantalla puede tener cambios en memoria) |

- Se agrupa por `hashPath` normalizado (trim); las rutas vacías se ignoran. Un
  job cuyo `hashPath` no está en `sources` genera igual una captura «huérfana».
- `HashcatState.hashCatalog` recalcula la proyección en cada lectura e incluye
  el job en pantalla sin duplicarlo por `id` (la copia en vivo manda sobre la
  persistida).

### Campos de captura

| Campo UI | Origen | Fallback |
|---|---|---|
| SSID | `HashcatHashSource.ssid` | `job.ssid` → `job.targetLabel` → «Red desconocida» |
| BSSID | `HashcatHashSource.resolvedBssid` (primera red con BSSID, luego `bssid`) | «Desconocido» |
| Fecha | `HashcatHashSource.captureAt`: `HandshakeRecord.finishedAt` en el historial (el registro también exige `startedAt`, pero la proyección usa `finishedAt`), `HashcatLaunchData.captureAt` en el seed | Fecha del intento más antiguo → «Fecha desconocida» |
| `hashCount` | `HashcatHashSource.hashCount` | `totalHashes` del job representativo (el más reciente) → `0` |
| Canal | `HashcatHashSource.channel` | No se muestra |
| Redes | `HashcatHashSource.networks` (`ssid`, `bssid`, `hashCount = eapol + pmkid`) | Lista vacía; se oculta la red única que repite la cabecera |
| Archivo | Basename de `hashPath` | `—` |
| `attempts` | Jobs del mismo `hashPath`, ordenados por fecha descendente | Lista vacía = «Sin intentos todavía» |
| `status` | Derivado de los intentos (ver abajo) | `untried` |
| `findings` | Unión de los hallazgos de los intentos (ver contraseñas) | Lista vacía |

### Campos de un intento

| Campo UI | Origen |
|---|---|
| Diccionario | `wordlistSource` + `wordlistPath`: `ssid` → «Diccionario SSID»; `bundled` → «Incluido: nombre»; `system`/`custom` → basename; vacío → «Diccionario» |
| Reglas | `ruleIds` mapeados a `HashcatRuleCatalog.byId(id).label`; un id desconocido se muestra tal cual; vacío → «Sin reglas» |
| Perfil | `HashcatEffortProfile.fromId(profileId).label` |
| Fecha | `finishedAt` → `startedAt` → `createdAt` |
| Resultado | `status` → `HashcatAttemptOutcome` (`running`, `queued`, `paused`/`pausedThermal` → `paused`, `stopped`, `failed`, `exhausted`; `completed` → `cracked` si hay hallazgos, si no `exhausted`) |
| Hallazgos | `job.findings` y `job.recoveredHashes` |
| Dispositivo | `job.deviceName` (no se pinta en la tarjeta) |

Estados de captura, por prioridad: `cracked` (algún intento con hallazgos o
`recoveredHashes > 0`), `inProgress` (algún `running`/`queued`), `paused`
(algún `paused`), `unsuccessful` (todos agotados/detenidos/fallidos) y
`untried` (sin intentos).

### Contraseñas

- La lista de hallazgos de la captura se fusiona recorriendo los intentos de
  más reciente a más antiguo y deduplicando por `hash`: gana la contraseña del
  intento más reciente.
- `recoveredCount` usa el número de hallazgos únicos; si no hay lista, el
  máximo `recoveredHashes` declarado por los intentos.
- La UI muestra `HashcatFinding.maskedPassword` por defecto y revela el valor
  solo con **Ver contraseña** de esa tarjeta. El listado de intentos no incluye
  contraseñas y estas no se escriben en logs, errores ni telemetría.

### Campos solo en memoria

- `HashcatHashSource` no se persiste: `captureAt`, `channel`, `bssid` y
  `networks` se reconstruyen en cada carga desde el historial de handshakes o
  desde `HashcatLaunchData`.
- `HashcatLaunchData.captureAt` es contexto de navegación; no existe en
  `HashcatJob`.
- `HashcatJob` no guarda `captureAt` ni `channel`; para la tarjeta solo aporta
  `hashPath`, `ssid`, `targetLabel`, `totalHashes` y sus fechas. Si la captura
  desaparece del historial, el catálogo sigue mostrando el job huérfano con
  esos metadatos y sin BSSID, canal ni redes.

## Catálogo de recursos

### Reglas (`HashcatRuleCatalog`)

| `ruleId` | Archivo | Contenido |
|---|---|---|
| `basic` | `dd_basic.rule` | Sufijos/prefijos, mayúsculas y sustituciones frecuentes. |
| `years` | `dd_years.rule` | Años 1990–2030. |
| `ssidSuffix` | `dd_ssid_suffix.rule` | Variantes típicas del SSID (`!`, `123`, `2024!`, …). |
| `leet` | `dd_leet.rule` | Sustituciones leet (`a→@`, `e→3`, `i→1`, `o→0`). |
| `combo` | `dd_combo.rule` | Capitalización + año + símbolo. |

`fallback = basic`. Los assets viven en `assets/hashcat/rules/` (declarados en
`pubspec.yaml`) y se copian a `<resources>/rules/` con `syncRules`, sin
reescribir el archivo si el contenido no cambió.

### Diccionarios

| Origen (`HashcatWordlistSource`) | Ruta | Se copia |
|---|---|---|
| `system` | `/usr/share/wordlists`, `/usr/share/hashcat`, `/opt/dry_devil/wordlists` | No |
| `bundled` | `<resources>/wordlists/dd_common.txt` | Sí, desde `assets/hashcat/wordlists/` |
| `custom` | directorio personalizado de la query | No |
| `ssid` | `<jobDir>/ssid_candidates.txt` | Sí, generado por la app |

- `HashcatResources` escanea hasta 2 niveles, ignora archivos que no acaben en
  `.txt`, descarta los mayores de 2 GB y limita a 200 diccionarios.
- `HashcatSsidCandidates.generate` produce hasta 2000 candidatos: SSID tal
  cual, minúsculas, mayúsculas, capitalizado, variantes con `-`/`_` y sufijos
  (`1`, `123`, `!`, `2024!`, …) más los años 1990–2030.

## Archivos en disco

```text
<application-support>/dry_devil/hashcat/
  jobs/<safeId>/
    restore               # restore nativo de hashcat
    hashcat.potfile       # potfile privado
    found.txt             # outfile (--outfile-format=2)
    ssid_candidates.txt   # solo si wordlistSource == ssid
    hashcat.log           # ruta reservada para el log del job
  resources/
    rules/
      dd_basic.rule
      dd_years.rule
      dd_ssid_suffix.rule
      dd_leet.rule
      dd_combo.rule
    wordlists/
      dd_common.txt
```

- `safeId` reemplaza cualquier carácter fuera de `[a-zA-Z0-9_-]` por `_`.
- `hashPath` apunta a la captura original del handshake y es solo una
  referencia: el módulo hashcat no la copia ni la borra.
- El diccionario del sistema se referencia por ruta. El generado desde el SSID
  vive en `ssid_candidates.txt` porque es pequeño y debe sobrevivir al
  reinicio.
- Las reglas se copian una sola vez al directorio de recursos compartido, no
  al directorio de cada job.
- `hashcat.log` está definido en `HashcatJobPaths.logPath`, pero el flujo
  actual no escribe en él; la consola vive en memoria (2000 líneas).

## Modelo

```mermaid
erDiagram
  HASHCAT_JOBS ||--o{ HASHCAT_JOB : contains
  HASHCAT_JOB ||--o{ HASHCAT_FINDING : persists
  HASHCAT_JOB ||--o{ HASHCAT_JOB_RULE : uses
  HASHCAT_JOB ||--|| HASHCAT_JOB_FILES : owns
  HASHCAT_JOB ||--o| HASHCAT_JOB_ERROR : may_have
  HASHCAT_JOB {
    string id PK
    int schemaVersion
    string status
    string createdAt
    string updatedAt
    string startedAt
    string finishedAt
    string targetLabel
    string ssid
    string hashPath
    int hashMode
    string profileId
    string wordlistPath
    string wordlistSource
    int deviceId
    string deviceName
    string deviceType
    bool autoPauseEnabled
    int tempThresholdC
    int progressDone
    int progressTotal
    int recoveredHashes
    int totalHashes
    double maxTemperatureC
    string sessionName
    int exitCode
  }
  HASHCAT_FINDING {
    string hash
    string password
  }
  HASHCAT_JOB_RULE {
    string ruleId
  }
  HASHCAT_JOB_FILES {
    string restoreFilePath
    string potfilePath
    string outfilePath
    string ssidWordlistPath
    string logPath
  }
  HASHCAT_JOB_ERROR {
    string code
  }
```

`ruleIds`, `findings` y las rutas son listas/campos embebidos en el mismo
documento; el diagrama los separa para hacer visibles las relaciones.

## Ciclo de vida, retención y limpieza

```mermaid
stateDiagram-v2
  [*] --> queued: se crea el borrador
  queued --> running: start
  running --> paused: pause / autoPause
  running --> paused: salida 3 (checkpoint)
  paused --> running: resume (restore)
  running --> completed: salida 0
  running --> exhausted: salida 1
  running --> stopped: salida 2 / Detener
  running --> failed: salida >= 4
  paused --> stopped: stop
  paused --> running: auto-pausa reanudada
  completed --> [*]: 30 días
  exhausted --> [*]: 30 días
  stopped --> [*]: 30 días
  failed --> [*]: 30 días
  paused --> [*]: 30 días desde la última actividad
```

- **Carga** (`loadJobs`): se calcula `cutoff = ahora - 30 días`. Todo job que
  no sea el run activo y cuya fecha más reciente (`updatedAt` o `createdAt`)
  sea estrictamente anterior al `cutoff` se elimina de la caja y se omite de
  la lista. La retención se aplica también a `paused`/`running` huérfanos.
  El borrado de expiración elimina solo el documento Hive; el directorio
  `jobs/<id>/` no se borra en ese camino.
- **Normalización**: un job `running` que no es el proceso activo se reescribe
  como `paused` (la app se cerró o la sesión murió). Nunca se reanuda solo. Si
  la reescritura falla, se conserva `paused` en memoria y se registra un
  warning.
- **Restore**: la existencia y validez del archivo `restore` se comprueba al
  pulsar **Reanudar** (`restoreJob`), no durante la carga. Si falta o no es
  reanudable, el job sigue en la lista y se devuelve `hashcat_restore_missing`.
- **Tope**: el historial devuelve como máximo **50** jobs tras ordenar por
  `updatedAt` descendente y, en empate, por `id` descendente. No se borran
  documentos por superar ese tope; solo se limita lo que se carga.
- **Borrado manual**: si el job es el activo, se interrumpe el proceso y se
  limpia el estado; después se borra el documento y el directorio del job. Si
  falla cualquiera de los dos pasos se devuelve `GenericError`; como el borrado
  del documento va primero, un fallo posterior puede dejar el directorio
  huérfano.
- **Progreso**: el repositorio persiste como máximo cada 30 s. Un fallo de
  escritura durante el poll no detiene el job; un fallo al persistir un
  control devuelve `GenericError`.

## Acceso

- `HiveHashcatJobStore` abre `Box<dynamic>` de `hashcat_jobs` de forma lazy y
  normaliza mapas/listas anidados a `Map<String, dynamic>`.
- `HashcatRepository` mapea `HashcatJob.toMap`/`fromMap`, ordena el historial y
  aplica retención, tope y normalización.
- `HashcatService.loadJobs` traduce `Result<List<HashcatJob>>` a
  `HashcatJobsSuccess`/`HashcatJobsFailed`; se llama al cargar el módulo y al
  refrescar el historial.
- El potfile/outfile se leen en el repositorio; el cubit recibe el conteo y,
  cuando el operador lo pide, la lista de contraseñas.

## Seguridad

- `hashcat.potfile` y `found.txt` contienen **contraseñas en claro**; también
  se copian en `findings` dentro del documento Hive al finalizar el job. La UI
  las enmascara salvo que el operador pulse **Ver contraseñas**.
- El código no aplica `chmod 0600` explícito: los archivos quedan con los
  permisos del usuario que ejecuta la app (root en la Pi) y el directorio del
  job no se comparte. En un desarrollo sin root, revisa el `umask`.
- La UI no incluye contraseñas en capturas, mensajes de error ni telemetría; el
  log no recibe el contenido del potfile.
- El job no guarda el contenido del diccionario ni credenciales de red; solo
  rutas, metadatos, métricas y hallazgos.
