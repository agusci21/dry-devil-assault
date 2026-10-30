# Feature: Hashcat — cracking de capturas WPA

## Objetivo

Crackear las capturas `.hc22000`/`.22000` producidas por el módulo handshake
desde la pantalla táctil de 3,5" (480x320), en una Raspberry Pi Zero 2 W con
512 MB y en modo kiosk. Es una herramienta de **auditoría autorizada**: solo
debe usarse contra redes propias o con permiso explícito por escrito.

El módulo es un **asistente de siete pasos**, no un formulario. Cada pantalla
muestra una decisión, un resumen y dos acciones grandes (Atrás / Siguiente).
No hay teclado ni campos de texto: las rutas y los dispositivos se eligen de
listas táctiles, y los números con steppers.

## Decisiones de producto

- **Un solo trabajo activo** a la vez (512 MB de RAM). Se pueden conservar
  varios trabajos persistidos y reanudarlos de uno en uno.
- **Progreso con restore nativo** de hashcat más un job persistido en la caja
  Hive `hashcat_jobs` (ver `data-model.md`).
- **Selección manual de dispositivo** a partir de `hashcat -I`; la app no
  adivina el backend ni el índice.
- **Formato automático** `-m 22000` para `.hc22000`/`.22000`. El override
  manual vive en el paso **Avanzado**.
- **Reglas propias empaquetadas** en `assets/hashcat/rules/`; no se depende de
  las reglas del sistema.
- **Diccionarios del sistema** escaneados por `IHashcatResources`; además se
  incluye `dd_common.txt`. La opción **SSID del objetivo** genera un
  diccionario de candidatos derivado del SSID.
- **Temperatura**: poll cada 2 s. Aviso desde 75 °C. La auto-pausa es opcional,
  configurable y **desactivada por defecto** (umbral 80 °C). La pausa real usa
  `SIGSTOP` y la reanudación `SIGCONT`.
- **Perfiles de esfuerzo** (`light`, `balanced`, `intense`, `maximum`) que
  fijan `-w`, `-O` y las reglas; ver `effort-profiles.md`.

## Vistas del panel

`HashcatPanel` tiene tres vistas conmutables desde el **appbar** del shell
(`HashcatPanelView` en `HashcatState`): **Asistente**, **Hashes** y **Jobs**.
Cambiar de vista no reinicia el asistente ni pierde el borrador.

El appbar compacto de Hashcat concentra el contexto para no gastar la LCD. No
hay una segunda barra de navegación ni `WizardHeader`: el panel deja todo el
alto al contenido.

- Red (`targetLabel`) como título; `N hashes`, estado, porcentaje activo y
  temperatura en el subtítulo.
- Chevrones **Paso anterior** / **Paso siguiente** a los lados del título,
  visibles solo en la vista Asistente y sin job activo. En el paso Revisar el
  avance lo decide el propio paso.
- `DdSpeedDial` contextual al final de la fila con: **Asistente**, **Hashes
  capturados**, **Jobs guardados**, **Reconectar/Volver a modo gestionado**
  (solo si el cubit de handshake está vivo; seleccionado en modo monitor) y
  **Apagar**. El disparador se transforma en `X` al abrirse, con iconos de
  40 px en modo compacto.
- Sin barra horizontal de progreso ni texto `Paso n/7` en el appbar: el avance
  del job se lee en el subtítulo (`activeProgressLabel`) y en la vista de
  ejecución.

El cuerpo deja solo lo esencial; los bloques grandes son colapsables:

| Vista | Contenido | Colapsable |
|---|---|---|
| Asistente (`wizard`) | Los siete pasos o `RunView` | Detalles de ejecución y consola |
| Hashes (`hashes`) | `HashesView`: catálogo derivado de capturas e intentos | Detalles de la captura e intentos |
| Jobs (`jobs`) | `JobsView`: historial persistido de la caja `hashcat_jobs` | Detalles del job |

| Vista | Acciones |
|---|---|
| Asistente | Navegar, iniciar, pausar/reanudar/detener |
| Hashes | Actualizar, revelar/ocultar contraseña |
| Jobs | Reanudar, ver resultados, eliminar |

## Flujo de usuario (asistente)

El asistente arranca desde el panel de Hashcat con los datos de la captura
(`HashcatLaunchData`) que dejó el módulo handshake.

1. **Hash** (`hashSource`): combina la captura que abrió la feature con el
   historial de handshakes (`IHandshakeHistoryService.load`). Muestra SSID o
   BSSID, canal, número de hashes y ruta. La captura de origen queda
   preseleccionada; una entrada sin `.hc22000` se ve pero no es seleccionable.
   Sin captura válida no se puede iniciar.
2. **Perfil** (`profile`): cuatro tarjetas táctiles (Ligero, Equilibrado,
   Intenso, Máximo) con el resumen de flags (`-w`, `-O`, reglas). El detalle
   completo está en `effort-profiles.md`. Por defecto, **Equilibrado**.
3. **Diccionario** (`dictionary`): lista los `.txt` detectados en
   `/usr/share/wordlists`, `/usr/share/hashcat` y `/opt/dry_devil/wordlists`,
   más el incluido `dd_common.txt` copiado a
   `<resources>/wordlists/`. Una tarjeta especial, **SSID del objetivo**,
   genera candidatos a partir del SSID de la captura. El diccionario del
   sistema nunca se copia; se referencia por ruta.
4. **Reglas** (`rules`): muestra las cinco reglas empaquetadas con etiqueta,
   descripción y número de variantes. El perfil propone una selección; el
   operador puede cambiarla con toggles y restablecerla. Un id desconocido cae
   en `HashcatRuleCatalog.fallback` (`basic`).
5. **Dispositivo** (`device`): usa la lista obtenida con `hashcat -I` durante
   `load()`, con backend, tipo, índice y memoria. El operador elige **uno** de
   forma manual; no hay autoselección. Si `-I` falla o no devuelve
   dispositivos, el error queda en `devicesError` y se puede recargar.
6. **Avanzado** (`advanced`): override de modo (`-m`, por defecto el detectado
   o 22000), auto-pausa térmica (desactivada por defecto, umbral 40–100 °C con
   80 por defecto), forzado `--force` y las rutas de restore/potfile/outfile.
   No expone `-n`/`-u`. El sensor `hwmon` de hashcat no se usa para leer la
   temperatura: el dato viene de `thermal_zone0`.
7. **Revisar** (`review`): resumen de hash, perfil, diccionario, reglas,
   dispositivo y comando exacto (`HashcatArguments.command`). **Iniciar** crea
   el job en Hive y lanza hashcat; **Atrás** vuelve sin perder la selección.

### Ejecución, historial y control

- Vista de ejecución: estado, progreso, velocidad, ETA, temperatura,
  hallazgos y consola acotada. Acciones **Pausar**, **Reanudar** y **Detener**
  (con confirmación).
- El **historial** (`JobsView`) lista los jobs persistidos ordenados por
  `updatedAt` descendente; permite **Reanudar** un job pausado/detenido y
  **Eliminar** documento y directorio.
- Al terminar se muestran los hallazgos leídos del potfile/outfile; las
  contraseñas están enmascaradas hasta que el operador pide verlas.

### Listado de hashes (`HashesView`)

Vista de solo lectura que responde «qué capturé y qué se intentó». Se apoya en
una proyección pura, `HashcatHashCatalog.build(sources, jobs)`, y no crea caja
ni schema nuevos (ver `data-model.md`).

- **Carga y refresco**: al montar la vista se pide un `refreshHashes()` único
  (post-frame), salvo que ya haya una carga de jobs en curso. El botón
  **Actualizar** lo repite. `refreshHashes()` ejecuta `_collectSources()` —seed
  de `HashcatLaunchData` más `IHandshakeHistoryService.load`— y después
  `IHashcatService.loadJobs()`.
- **Sin resetear el wizard**: el refresco reemplaza `hashSources`, `jobs` y
  `error`, y reubica `selectedHashIndex` por `hashPath`; conserva `step`,
  `phase`, `job`, `draftConfig`, candidatos SSID y consola. Cambiar a
  **Asistente** devuelve al paso en curso.
- **Catálogo**: `HashcatState.hashCatalog` deriva de `hashSources` y de los
  jobs del historial, incluyendo el job en pantalla (`state.job`, activo o
  seleccionado) para reflejar progreso y hallazgos en vivo. Esa copia manda
  sobre la persistida y no se duplica por `id`. Las capturas se agrupan por
  `hashPath` y se ordenan por fecha descendente, SSID y ruta.
- **Job huérfano**: un job cuyo `hashPath` no aparece en las fuentes se muestra
  igual; SSID cae a `job.ssid`/`targetLabel`, no hay BSSID ni canal, la fecha
  es la del intento más antiguo y `hashCount` sale de `job.totalHashes`.
- **Vacío**: sin fuentes ni jobs se muestra el mensaje para capturar un
  handshake; mientras carga y no hay capturas, un `DdProgress`.
- **Contraseñas**: la tarjeta de una captura crackeada muestra el bloque de
  hallazgos con `maskedPassword`; **Ver contraseña** revela solo esa tarjeta y
  **Ocultar contraseña** la vuelve a enmascarar. El listado de intentos nunca
  muestra la contraseña. No se escriben contraseñas en logs, errores ni
  telemetría.

Estados de captura (`HashcatCaptureStatus`), por prioridad:

| Estado | Regla |
|---|---|
| `cracked` (Crackeado) | Algún intento tiene hallazgos o `recoveredHashes > 0`; también un intento `cracked`. |
| `inProgress` (En curso) | Sin crackear y con algún intento `running` o `queued`. |
| `paused` (Pausado) | Sin crackear ni correr y con algún intento `paused`. |
| `unsuccessful` (Sin éxito) | Todos los intentos son `exhausted`, `stopped` o `failed`. |
| `untried` (Sin probar) | La captura no tiene intentos. |

Resultado de cada intento (`HashcatAttemptOutcome`) derivado de
`HashcatJob.status`: `running`, `queued`, `paused`/`pausedThermal` → `paused`,
`stopped` → `stopped`, `failed` → `failed`, `exhausted` → `exhausted` y
`completed` → `cracked` si hay hallazgos, si no `exhausted`. La UI añade
«sin éxito» a agotado/detenido/fallido y «contraseña encontrada» a un intento
con hallazgos. Cada intento muestra diccionario (etiqueta legible), reglas,
perfil, fecha y resultado; nunca la contraseña.

Ramas de error del refresco:

- **Historial de handshakes**: si falla, se conservan las fuentes previas y se
  sigue con los jobs.
- **Jobs**: si `loadJobs` falla, se conservan los jobs previos.
- Los errores de ambas fuentes se combinan en `state.error` y se muestran con
  `DdAlert`; **Reintentar** vuelve a ejecutar `refreshHashes()`.
- Una fecha o unos metadatos ausentes no rompen la fila: la UI usa
  «Red desconocida», «Desconocido» o «Fecha desconocida».

### Navegación táctil y D-pad

- Todo el contenido de cada paso vive en un `DdScrollArea` con barra visible y
  botones arriba/abajo; nunca hay `ListView`/`ScrollView` crudos.
- Los botones principales miden al menos `AppConstants.minTouchTarget` (48
  lpx). Los steppers numéricos usan 36–40 px para caber en la LCD, excepción
  intencional del design system.
- `DdDpad` mueve el foco entre tarjetas y filas; **Aceptar** entra en el paso
  o confirma; **Atrás** vuelve al paso anterior. En listas largas, el D-pad
  hace scroll de una fila y mantiene la selección visible.
- Los toggles de reglas y la auto-pausa son botones de estado, no switches
  pequeños; el estado se comunica con icono **y** texto, no solo con color.
- No se usa teclado en pantalla en ningún paso. El modo y el umbral son
  `DdNumberStepper`; las rutas y listas, selecciones táctiles.

### Entrada desde handshake

El panel de handshake navega a Hashcat cuando hay hashes y pasa
`HashcatLaunchData` (etiqueta, ruta `.hc22000`, conteo y redes). El asistente
usa esa ruta como preselección, pero el job persistido guarda su propia ruta,
SSID y metadatos para poder reanudarse aunque el historial de handshakes
cambie.

## Cadena de responsabilidades

```mermaid
flowchart TD
  Panel[HashcatPanel<br/>Asistente / Hashes / Jobs] -->|BlocBuilder| Cubit[HashcatCubit]
  Panel -->|vista Hashes| Hashes[HashesView]
  Hashes -->|refreshHashes| Cubit
  Cubit -->|proyección pura| HashCatalog[HashcatHashCatalog]
  Cubit -->|paso, borrador y fase| Step[HashcatWizardStep / HashcatState]
  Cubit -->|perfil y flags| Profile[HashcatEffortProfile]
  Cubit -->|selección de reglas| Catalog[HashcatRuleCatalog]
  Cubit -->|aviso y auto-pausa| Policy[HashcatThermalPolicy]
  Cubit -->|load / loadJobs / start / restoreJob / control / readStatus| Service[IHashcatService]
  Cubit -->|capturas del historial| History[IHandshakeHistoryService]
  Service -->|Result a XxxOutput| Repo[IHashcatRepository]
  Service -->|temperatura del SoC| SysInfo[ISystemInfoService]
  Repo -->|hashcat -I, spawn, stdout/stderr| Runner[IProcessRunner]
  Repo -->|restore, potfile, outfile, SSID| Files[IHashcatFiles]
  Repo -->|reglas y diccionarios| Resources[IHashcatResources]
  Repo -->|write / readAll / delete| Store[IHashcatJobStore]
  Store -->|HiveBox| Hive[(hashcat_jobs)]
  Resources -->|assets/hashcat| Assets[reglas + dd_common.txt]
```

- El **componente** solo pinta el paso y reenvía acciones al cubit; si no
  recibe un cubit, lo resuelve desde `IoCManager`. El appbar del shell conmuta
  entre Asistente, Hashes y Jobs con el `DdSpeedDial`; `HashesView` y `JobsView`
  reciben el `HashcatState` y el cubit.
- `HashcatHashCatalog.build` es una proyección **pura** sobre
  `List<HashcatHashSource>` y `List<HashcatJob>`: no lee disco, no persiste y no
  altera el estado. `HashcatState.hashCatalog` la recalcula con el job en
  pantalla incluido.
- El **cubit** mantiene el asistente, la selección efímera, la fase
  (`idle`, `loading`, `starting`, `running`, `paused`, `finished`, `failed`) y
  el job activo. No toca procesos, archivos ni Hive.
- El **servicio** genera el id (`dd_<ms>_<hex>`), traduce `Result` a
  `XxxOutput` y, en `readStatus`, añade la temperatura leída de
  `ISystemInfoService`; si la lectura falla devuelve `null` sin romper el poll.
  La validación final del borrador y la composición de la orden viven en el
  repositorio (`HashcatRunConfig.validationErrors`, `HashcatArguments`), y el
  cubit bloquea antes con `startBlockers`.
- El **repositorio** es el único que habla con `IProcessRunner`,
  `IHashcatFiles`, `IHashcatResources` e `IHashcatJobStore`. Mantiene como
  máximo un proceso activo y un buffer de 2000 líneas de consola.
- El **store** solo escribe/lee/borra documentos; el mapeo a `HashcatJob` vive
  en el repositorio.

## Comando

Orden normal construida por `HashcatArguments.build`:

```text
hashcat -m <mode> -a 0 -w <1..4> [-O] -d <deviceId> [-D <backendFlag>] [--force] \
  [-r <regla> …] \
  --session <sessionName> \
  --restore-file-path <jobDir>/restore \
  --potfile-path <jobDir>/hashcat.potfile \
  --outfile <jobDir>/found.txt \
  --outfile-format=2 \
  --status --status-timer=2 \
  [--hwmon-temp-abort=<umbral>] \
  <hashPath> <wordlistPath>
```

- `-m` se deduce de la extensión (`.hc22000`/`.22000` → 22000) y solo se
  reemplaza por el override de **Avanzado**.
- `-d` usa el índice elegido en **Dispositivo**; `-D` se añade solo cuando el
  tipo tiene flag fiable (`cpu`, `gpu`, `fpga`) y se omite para `other`.
- `-O` lo activa el perfil; `--force` solo si el operador lo habilita.
- `--hwmon-temp-abort` solo se añade si la auto-pausa está activada. La app
  **no** depende de esa salida para su aviso ni para la pausa: la decisión la
  toma `HashcatThermalPolicy` con la temperatura de `thermal_zone0`.
- Al reanudar se usa el restore nativo:

  ```text
  hashcat --restore --session <sessionName> \
    --restore-file-path <jobDir>/restore \
    --potfile-path <jobDir>/hashcat.potfile \
    --outfile <jobDir>/found.txt --outfile-format=2 \
    --status --status-timer=2
  ```

- La salida de estado se normaliza (hashcat separa actualizaciones con `\r`)
  y se parsea a un estado tipado; las líneas crudas solo se muestran en la
  consola acotada.

## Estados

```mermaid
stateDiagram-v2
  [*] --> running: start
  running --> paused: pause / salida 3
  running --> paused: autoPause térmica
  paused --> running: resume (SIGCONT)
  running --> completed: salida 0
  running --> exhausted: salida 1
  running --> stopped: salida 2 / Detener
  running --> failed: salida >= 4
  completed --> [*]
  exhausted --> [*]
  stopped --> [*]: se puede reanudar con restore
  failed --> [*]
```

- El mapeo de códigos de hashcat es: `0` completado, `1` agotado, `2`
  detenido, `3` pausado (checkpoint) y `>= 4` fallido con
  `hashcat_exit_<code>`.
- Al cargar el historial, un job `running` que no es el run activo se
  normaliza a `paused` para poder reanudarlo; nunca se reanuda solo. La
  existencia real del restore se valida en `restoreJob`.
- `pausedThermal` existe en el enum, pero la auto-pausa persiste `paused`; la
  UI recuerda el motivo con `pausedByThermal`.
- `Paused` congela el proceso con `SIGSTOP`; `SIGCONT` reanuda y actualiza
  `updatedAt`. Detener envía la interrupción (`SIGINT`) y persiste `stopped`.

## Polling

- El estado se refresca cada **2 s** con un único ticker del cubit
  (`HashcatTimerFactory`, `pollInterval = 2 s`); no hay un timer por widget.
- Cada `readStatus` devuelve las líneas nuevas, el snapshot de progreso y los
  hallazgos del potfile. El repositorio persiste el progreso como máximo cada
  **30 s** (`persistInterval`).
- Tres errores consecutivos de lectura detienen el poll y muestran un aviso;
  una lectura correcta lo recupera. Un estado terminal o pausado también
  detiene el poll.
- La temperatura se consulta en el mismo ciclo. Aviso a **75 °C**; con
  auto-pausa activa, al alcanzar el umbral (80 °C por defecto) el cubit llama a
  `controlJob(pause)`, marca `pausedByThermal` y ofrece **Reanudar**.

## Errores

| Falla | `AppError` | UI |
|---|---|---|
| `hashcat` no instalado o `-I` sin dispositivos | `NotFound('hashcat_unavailable')` | Aviso en Dispositivo; recargar |
| Fallo al listar diccionarios | `CouldNotExecute('hashcat_wordlist_list_failed')` | Aviso en Diccionario |
| Fallo al escribir el diccionario SSID | `CouldNotExecute('hashcat_ssid_wordlist_failed')` | Aviso al iniciar |
| Configuración inválida | `InvalidOperation('hashcat_invalid_config')` | Aviso en Revisar |
| Ya hay un job activo | `InvalidOperation('hashcat_job_active')` | Aviso; detener el activo |
| Captura ausente | `NotFound('hashcat_hash_missing')` | Aviso en Hash |
| Diccionario ausente | `NotFound('hashcat_wordlist_missing')` | Aviso y volver a elegir |
| Fallo de filesystem | `CouldNotExecute('hashcat_files_unavailable')` | `DdAlert` |
| Fallo al resolver reglas | `CouldNotExecute('hashcat_rules_failed')` | `DdAlert` |
| Fallo al preparar el job | `CouldNotExecute('hashcat_job_prepare_failed')` | `DdAlert` |
| Fallo al lanzar | `CouldNotExecute('hashcat_start')` | Error + Reintentar |
| Job inexistente | `NotFound('hashcat_job_missing')` | Volver a la lista |
| Job no reanudable | `InvalidOperation('hashcat_job_not_resumable')` | Aviso |
| Restore ausente o ilegible | `CouldNotExecute`/`NotFound('hashcat_restore_missing')` | Aviso; el job sigue en la lista |
| Control sobre un job no activo | `NotFound('hashcat_job_not_active')` | Aviso |
| Pausar/reanudar en estado inválido | `InvalidOperation('hashcat_invalid_state')` | Aviso; se conserva el estado |
| Job terminado con error | `CouldNotExecute('hashcat_job_failed', details: hashcat_exit_N)` | Error + Reintentar |
| Fallo al persistir un control | `GenericError()` | `DdAlert`; se conserva el estado |
| Fallo al cargar el historial | `GenericError()` | Aviso; el resto del asistente sigue |
| Fallo al refrescar la vista Hashes | `AppError` del historial o de `loadJobs` | `DdAlert` + Reintentar; se conservan fuentes y jobs previos |
| Lectura de temperatura | no es error; `temperatureC = null` | «Temperatura no disponible» |
| Lectura de estado | `AppError` del servicio | Error; tras 3 fallos se detiene el poll |

Además, el cubit bloquea el inicio con avisos legibles si falta captura,
diccionario/dispositivo o los candidatos SSID, o si la configuración tiene
valores inválidos. Los detalles crudos de stderr no se filtran a la UI.

## Rendimiento y límites

- Un solo proceso hashcat activo; 512 MB de RAM y CPU sin GPU.
- Consola: 2000 líneas en el repositorio y 2000 en el estado del cubit.
- Persistencia de progreso como máximo cada 30 s; el poll de UI es cada 2 s.
- El historial carga como máximo **50** jobs y descarta los que superan
  **30 días** desde su última actividad (`updatedAt` o `createdAt`).
- Las reglas se copian una sola vez a `<resources>/rules/` y se reutilizan; los
  diccionarios del sistema no se copian.
- El potfile se lee durante el poll para contar hallazgos; al finalizar se leen
  potfile y outfile. La UI muestra solo el resumen y los hallazgos bajo
  demanda.
- No se crea un timer por widget ni se acumulan listeners: el ticker y las
  suscripciones de stdout/stderr se cancelan al pausar, terminar o cerrar.
- La vista Hashes no mantiene estado propio del catálogo: `hashCatalog` se
  recalcula al construir sobre listas ya cargadas. El único estado local es qué
  tarjetas revelan la contraseña y la marca de refresco inicial.

## Dependencias binarias

- `hashcat` (obligatorio, `Depends` del `.deb`). Se comprueba con
  `hashcat -I`; el `.deb` también instala `pocl-opencl-icd` para CPU.
- Un ICD de OpenCL utilizable: `pocl-opencl-icd` en CPU o el del fabricante
  para GPU. En la Pi Zero 2 W solo hay CPU.
- `hcxpcapngtool` (paquete `hcxtools`) es opcional para el módulo hashcat: la
  captura ya llega convertida desde handshake. Si el operador elige un `.cap`,
  el paso Hash explica que primero debe convertirse.
- La temperatura se lee de `/sys/class/thermal/thermal_zone0` mediante
  `ISystemInfoService`; no se invoca `sensors` desde la UI.
