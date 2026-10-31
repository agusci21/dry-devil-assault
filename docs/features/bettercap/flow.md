# Feature: Bettercap

## Objetivo

Controlar el motor real de **Bettercap** desde la pantalla táctil de 3,5"
(480x320) de la Raspberry Pi, sin teclado y sin consola interactiva. El motor se
lanza como proceso hijo y se habla con él por su **API REST + WebSocket en
loopback**. El módulo cubre auditoría LAN: descubrimiento, ARP spoofing,
sniffing, DNS spoofing y proxies HTTP/HTTPS.

> ⚠️ **Solo entornos de prueba autorizados.** Las técnicas activas interceptan o
> modifican tráfico. Usa el módulo únicamente en redes propias o con
> autorización escrita. Ver el disclaimer del [`README`](../../../README.md).

El inicio del plan se confirma con una pulsación sostenida de 1,5 s. Todo plan
tiene auto-parada (1–30 min) y botón **Detener todo**. La app **no arranca el
motor al abrir el módulo ni al iniciar la aplicación**.

- Requiere `bettercap` >= 2.30.0 en `PATH`, root y al menos una interfaz con
  IPv4.
- Un motor = una interfaz. Un solo motor gestionado por app.
- WiFi managed puede usarse para LAN; el modo monitor no tiene IPv4 y no se
  ofrece como interfaz útil.

## Flujo de usuario

### Sesión (no ruteada)

1. En el panel lateral se elige **Bettercap**. Se monta `BettercapPanel` y se
   abre la vista **Hosts**; no se lanza ningún proceso. La vista **Sesión**
   existe en el módulo pero no se rutea desde el panel.
2. El componente carga interfaces (`ip`), el último borrador saneado de Hive y
   las últimas ejecuciones.
3. El operador arranca el motor con el icono de reproducción de la cabecera,
   usando la interfaz preseleccionada (la de la ruta por defecto). El
   repositorio hace el preflight completo y, si todo pasa, arranca el proceso y
   espera readiness.
4. La cabecera muestra `Hosts (N) · <fase del motor>`; no hay desplegable de
   métricas ni menú jerárquico de acciones. La vista Sesión, si se montara,
   muestra estado, versión detectada, IPv4/CIDR, gateway y el estado del plan.
5. El icono de parada de la cabecera apaga módulos, envía SIGINT, cierra API/WS
   y borra el caplet. Si había un plan, el historial ya quedó registrado por el
   repositorio.
6. La vista Sesión conserva el panel plegable **Últimas ejecuciones** con las 5
   más recientes y su detalle. Si el último stop no confirmó la restauración
   ARP, queda un banner persistente con **Reintentar restauración**.

### Hosts

1. El panel monta la vista **Hosts** y la cabecera muestra
   `Hosts (N) · <fase del motor>`. La vista no repite ese contador. La vista
   **Sesión** existe en el módulo pero no está ruteada y tampoco tiene acciones
   manuales de descubrimiento.
2. El descubrimiento es automático: cuando `startEngine` termina en éxito, el
   cubit arranca un bucle permanente. Ya no existen los botones **Descubrir**,
   **Cancelar**, **Actualizar** ni **Limpiar objetivos**, ni un aviso de
   "descubrimiento finalizado".
3. Cada ciclo llama a `discoverHosts`: el servicio ejecuta `net.recon on`,
   enciende `net.probe`, lo mantiene **15 s** y lo apaga. Antes de
   `net.probe on` envía, **best-effort**, `set net.probe.mdns true`,
   `set net.probe.nbns true`, `set net.probe.upnp true` y
   `set net.probe.wsd true`: amplían las sondas nativas y, si la versión de
   Bettercap no conoce una opción, el error se ignora y el ciclo continúa.
   Después el cubit hace `refreshHosts(force: true)` y repite el ciclo sin
   intervención.
4. Si un ciclo falla, el cubit emite `hostsError` y reintenta cada **5 s**
   (`discoveryRetryDelay`). `hostsLoading` solo se muestra en la primera carga
   (lista vacía); en los ciclos posteriores no hay spinner.
5. El bucle se detiene al parar el motor, cuando el proceso sale o falla y al
   cerrar el cubit. `stopEngine` cancela el descubrimiento en vuelo antes de
   apagar el motor.
6. Los eventos `endpoint.new` / `endpoint.update` / `endpoint.lost` actualizan
   la lista de forma incremental.
7. La vista muestra las alertas de error (con reintento de la lista) y, cuando
   hay hosts, el contador `N de 16 seleccionados`. La lista ocupa todo el alto
   restante, se ordena por IPv4 ascendente (sin IPv4 al final) y **no se
   pagina**: `DdScrollArea` scrollea solo si el contenido no cabe.
8. Cada fila muestra el hostname/alias como título y la IPv4 como subtítulo; si
   el host no tiene nombre, la IPv4 es el título. No se muestra la MAC y no hay
   botón de información ni pantalla de detalle.
9. Tocar una fila alterna su selección (uno o muchos) mediante
   `targetMacs` / `toggleTarget`, con máximo **16** y solo para hosts con IPv4.
   La selección se poda cuando el host desaparece, con aviso. En este punto no
   hay acción de aplicar objetivos ni cambios en el wizard/plan.

#### Ayuda Nmap (opcional, segundo plano)

Bettercap descubre primero; Nmap solo completa el inventario. El ajuste vive en
**Ajustes → Bettercap** (subtítulo `Descubrimiento de hosts` en el appbar; se
guarda con **Guardar** y se aplica al volver al módulo, sin reiniciar): ver
[`settings/flow.md`](../settings/flow.md).

| Nivel | Comando |
|---|---|
| `0` | — |
| `1` (defecto) | `nmap -sn -R <CIDR>`: ping sweep + DNS inverso |
| `2` | Nivel 1 + `-sU -p137,5353 --script nbstat,dns-service-discovery` sobre hasta 16 IPs sin nombre: NetBIOS/mDNS |

- Se lanza **tras cada refresco** de hosts, con **throttle de 60 s**
  (`nmapAssistInterval`) y **una sesión a la vez**.
- Se cancela al parar el motor, salir del módulo, cerrar la app o cambiar de
  interfaz; el resultado de una sesión cancelada se descarta.
- Reutiliza `INmapService`, `INmapCommandBuilder` y `NmapReportParser` del
  módulo Nmap: no hay segunda implementación de procesos ni de XML.
- Si `nmap` falta o falla, el cubit emite un aviso único
  `Ayuda Nmap no disponible`, desactiva la ayuda hasta el siguiente arranque del
  motor y **no** interrumpe el descubrimiento nativo.
- **Merge**: los datos nativos ganan; Nmap solo rellena `ipv4`, `hostname` y
  `vendor` vacíos. Los hosts vistos solo por Nmap se añaden con su MAC, son
  seleccionables y se podan como cualquier otro cuando desaparecen.

### Eventos (crudo)

1. La vista se llama **Eventos (crudo)** y nunca se abre automáticamente.
2. Muestra `HH:MM:SS.mmm TAG <json>` sin agregar. El buffer es FIFO de **500**
   eventos; la ventana de render es de **120** y **Ver anteriores** carga el
   bloque previo.
3. Controles: **Pausar/Reanudar** (congela la vista, sigue buffereando y muestra
   `+N nuevos`), **Auto-seguir**, filtro cíclico (`Todos`, `Hosts`, `Tráfico`,
   `Spoof`, `Sistema`), **Limpiar** e **Ir al final**.
4. Tocar una línea abre el detalle con el JSON completo (hasta 4096 caracteres)
   en un `DdScrollArea`.
5. Un frame malformado incrementa `malformados` y no rompe la vista. Si el
   motor está detenido, se muestra el último buffer congelado.

### Plan (asistente de 5 pasos) y ejecución

1. **Entorno**: interfaz, duración (1–30 min, por defecto 5) y exportación de
   eventos (OFF por defecto).
2. **Objetivos**: resumen de los objetivos seleccionados (chips con `×`),
   contador `N/16` y **Ir a Hosts**.
3. **Técnicas**: tarjetas de `ARP spoof`, `Sniff`, `DNS spoof`, `Proxy HTTP` y
   `Proxy HTTPS`. El setup `net.recon` + `net.probe` es implícito.
4. **Parámetros**: solo las tarjetas de las técnicas elegidas. Los ajustes
   nicho (`intervalMs`, `ttl`, `sslstrip`, `savePcap`) van en
   `Opciones avanzadas` al final del paso.
5. **Revisión**: resumen, comandos exactos, advertencias y
   `DdHoldButton('Mantener para iniciar', 1500 ms)`.
6. **Ejecución**: estado, tiempo transcurrido/restante, chips de módulos,
   contadores por categoría, últimos 3 eventos y acciones **Detener plan**,
   **Detener todo** y **Ver eventos**.
7. El repositorio del motor impone la **auto-parada** con un `Timer` propio. Al
   vencer ejecuta `stopPlan(timeout)` aunque la vista no esté montada y emite
   `planAutoStopped`. La UI solo refleja el aviso.
8. **Detener plan** apaga los módulos intentados en orden inverso, restaura ARP
   y deja el motor listo. **Detener todo** hace lo anterior y además detiene el
   motor (SIGINT). La parada del motor se hace únicamente desde la cabecera de
   Bettercap; el shell no tiene un botón global de parada.

### Historial

1. Cada ejecución terminada se persiste **una sola vez** desde el repositorio
   (manual, timeout, fallo, pérdida de motor o cierre de app) mediante
   `IBettercapRunRecorder`.
2. Se conservan **50** ejecuciones; al guardar una nueva se eliminan las más
   antiguas por `startedAt`.
3. El documento guarda id, fechas, interfaz, snapshot de objetivos, técnicas,
   duración, motivo, resultado, contadores por tag y ruta de export si existe.
   **Nunca** guarda credenciales, eventos crudos ni payloads.
4. Un fallo de Hive no bloquea la parada de red: se avisa con
   `No se pudo guardar el historial`.

## Cadena

```mermaid
flowchart LR
  UI[BettercapPanel] --> CUBIT[BettercapCubit]
  CUBIT --> ES[IBettercapEngineService]
  CUBIT --> PS[IBettercapPlanService]
  CUBIT --> HS[IBettercapHistoryService]
  CUBIT --> NA[IBettercapNmapAssistService]
  NA --> NS[INmapService + builder/parser de Nmap]

  ES --> ER[IBettercapEngineRepository]
  PS --> ER
  PS --> SET[IBettercapSettingsRepository]
  HS --> HR[IBettercapHistoryRepository]

  ER --> RUN[BettercapPlanRunner]
  RUN --> REC[IBettercapRunRecorder]
  REC --> HR
  ER --> CMD[BettercapCommandBuilder]
  RUN --> CMD

  ER --> API[IBettercapApiClient]
  ER --> EVT[IBettercapEventChannel]
  ER --> PROC[IProcessRunner]
  ER --> CAP[ICapletStore]
  ER --> PORT[IPortAllocator]
  ER --> IFACE[INetworkInterfacesSource]
  ER --> PROBE[IPortProbe]
  ER --> SHUT[IAppShutdownCoordinator]
  RUN --> EXP[IBettercapEventExporter]

  HR --> STORE[IBettercapStore]
  SET --> STORE
  STORE --> HIVE[(Hive: bettercap_runs / bettercap_settings)]
```

Notas de la cadena:

- `BettercapCubit` cachea interfaces, hosts, objetivos, eventos y borrador; el
  shell conserva el cubit al cambiar de feature para no cortar el motor.
- `IBettercapEngineRepository` es singleton y el único punto que conoce el
  proceso, el cliente HTTP, el canal WS y los módulos realmente intentados.
- `BettercapPlanRunner` ejecuta el plan, mantiene los contadores, abre/cierra el
  exportador y arranca el temporizador de auto-parada.
- `IBettercapRunRecorder` desacopla el motor del historial: la ejecución se
  guarda aunque la UI ya no esté viva.
- `IBettercapNmapAssistService` es opcional y solo lo usa el cubit cuando el
  nivel de ayuda es distinto de `0`. No conoce el motor ni el plan.
- `dart:io` queda confinado a `lib/integrations/**`; el módulo no habla sockets
  ni procesos directamente.

## Secuencia de arranque del motor

```mermaid
sequenceDiagram
  participant UI as BettercapPanel
  participant C as BettercapCubit
  participant S as EngineService
  participant R as EngineRepository
  participant P as IProcessRunner
  participant A as API REST
  participant W as WebSocket

  UI->>C: startEngine()
  C->>S: startEngine(input)
  S->>R: start(query)
  R->>P: which bettercap + bettercap -version + id -u + pgrep
  R->>R: puerto libre + credenciales + caplet 0600
  R->>P: start(bettercap -no-colors -no-history -iface <if> -caplet <ruta>)
  loop readiness 250 ms, máx. 10 s
    R->>A: GET /api/session/started-at
  end
  R->>A: GET /api/session/interface + gateway
  R->>W: connect /api/events?n=100
  R->>R: borrar caplet
  R-->>S: Success(BettercapEngine)
  S-->>C: StartBettercapEngineSuccess
  C-->>UI: fase ready
```

## Estados

### Motor

```mermaid
stateDiagram-v2
  [*] --> missing
  missing --> stopped: bettercap instalado
  missing --> orphan: pgrep encuentra proceso
  orphan --> stopped: pkill -INT y proceso termina
  stopped --> starting: Icono iniciar motor
  starting --> ready: readiness OK
  starting --> failed: timeout / error de arranque
  ready --> running: plan iniciado
  ready --> degraded: WS caído y 3 reintentos
  running --> stopping: Detener plan / Detener todo
  running --> degraded: WS caído (el plan sigue por HTTP)
  running --> failed: proceso muere (engineLost)
  stopping --> ready: módulos apagados y ARP restaurado
  stopping --> stopped: Icono detener motor
  degraded --> ready: reconexión
  failed --> starting: Reintentar
  stopped --> [*]
```

- `missing` se muestra como **Sin instalar** cuando falta el binario o la versión
  no es compatible.
- `failed` conserva el último error normalizado y ofrece **Reintentar**.
- `degraded` mantiene el motor vivo; los comandos de parada siguen disponibles
  por HTTP.
- El cierre de la app ejecuta la parada registrada en
  `IAppShutdownCoordinator`; systemd refuerza con SIGINT en `ExecStop` y
  `ExecStopPost`.

### Plan

```mermaid
stateDiagram-v2
  [*] --> idle
  idle --> configuring: editar borrador
  configuring --> configuring: cambiar paso / técnica / parámetro
  configuring --> starting: hold 1,5 s + validación OK
  starting --> running: módulos arriba
  starting --> failed: comando rechazado / rollback
  running --> stopping: Detener plan / Detener todo
  running --> finished: timeout (auto-parada)
  running --> failed: motor perdido
  stopping --> finished: módulos off + ARP restaurado
  stopping --> failed: fallo de parada / restauración
  finished --> configuring: Nuevo plan
  failed --> configuring: corregir y reintentar
  finished --> [*]
```

- `finished` y `failed` refrescan el historial desde Hive.
- La validación es pura (sin red) salvo el sondeo de puertos de proxy, que abre
  y cierra sockets locales de forma inmediata.
- Un fallo de arranque deja `failed`, apaga en orden inverso lo intentado y
  registra una ejecución con duración 0 y `errorCode`.

## Errores normalizados

La UI nunca muestra excepciones ni stderr: usa
`bettercap_exception_texts.dart` y `AppError`. Los detalles van al log.

| Código | `AppError` | Texto UI | Presentación |
|---|---|---|---|
| `bettercap_unavailable` | `NotFound` | `Bettercap no está instalado` | `DdAlert` + **Instalar** / **Reintentar** |
| `bettercap_version_unsupported` | `InvalidOperation` | `Se requiere Bettercap 2.30 o superior` | `DdAlert` |
| `root_required` | `InvalidOperation` | `La app debe ejecutarse como root` | `DdAlert` |
| `engine_orphan` / `bettercap_orphan` | `InvalidOperation` | `Hay un proceso bettercap en ejecución` | Banner + **Detener proceso huérfano** |
| `engine_orphan_check_failed` | `CouldNotExecute` | Fallback de error | `DdAlert` + **Reintentar** |
| `engine_start_timeout` / `bettercap_api_timeout` | `CouldNotExecute` | `Bettercap no respondió a tiempo` | `DdAlert` + **Reintentar** |
| `engine_start_failed` / `bettercap_start` | `CouldNotExecute` | `Bettercap no pudo iniciarse` | `DdAlert` + **Reintentar** |
| `bettercap_api_auth` | `CouldNotExecute` | `Error de autenticación con el motor` | `DdAlert` |
| `bettercap_api_connection` | `CouldNotExecute` | `Sin conexión con el motor` | Banner + **Reiniciar motor** |
| `command_failed` / `bettercap_module_start_failed` | `CouldNotExecute` | `No se pudo iniciar un módulo del plan` | Banner de ejecución fallida |
| `bettercap_engine_lost` / `engine_lost` | `CouldNotExecute` | `El motor se detuvo inesperadamente` | Banner persistente + nota de restauración |
| `bettercap_events_disconnected` | `CouldNotExecute` | `Eventos desconectados` | Banner `degraded` + **Reconectar** |
| `bettercap_restore_failed` | `CouldNotExecute` | `No se pudo confirmar la restauración ARP` | Banner persistente + **Reintentar restauración** |
| `bettercap_stop_failed` | `CouldNotExecute` | Fallback de parada | Aviso en el reporte de stop |
| `targets_max` | `InvalidOperation` | `Máximo 16 objetivos` | `DdAlert` |
| `target_stale` | `InvalidOperation` | `Un objetivo ya no está visible` | `DdAlert` breve |
| `targets_empty` | `InvalidOperation` | `Selecciona al menos un objetivo` | Bloquea **Siguiente** |
| `techniques_empty` | `InvalidOperation` | `Selecciona al menos una técnica` | Bloquea **Siguiente** |
| `gateway_unavailable` / `gateway_missing` | `InvalidOperation` | `La interfaz no tiene gateway; ARP no está disponible` | `DdAlert` |
| `proxy_port_busy` / `port_busy` | `CouldNotExecute` | `Puerto ocupado; elige otro` | `DdAlert` en Parámetros |
| `proxy_same_port` | `InvalidOperation` | `Los proxies no pueden usar el mismo puerto` | `DdAlert` |
| `plan_duration_invalid` | `InvalidOperation` | `Duración entre 1 y 30 minutos` | Bloquea **Siguiente** |
| `dns_domain_invalid` / `dns_domains_empty` | `InvalidOperation` | `Dominio no permitido` / `Selecciona al menos un dominio` | `DdAlert` |
| `dns_address_unavailable` | `InvalidOperation` | `Elige una dirección válida para DNS` | `DdAlert` |
| `invalid_interface` | `NotFound` | `Elige una interfaz válida con IPv4` | `DdAlert` |
| `bettercap_capture_dir` | `CouldNotExecute` | `No se pudo preparar el directorio de captura` | Aborta si `savePcap`; si solo exporta, aviso |
| `history_save_failed` | `GenericError` | `No se pudo guardar el historial` | Banner, sin bloquear la parada |
| `export_failed` | `GenericError` | `No se pudo exportar eventos` | Aviso, sin abortar el plan |

## Reglas de seguridad

- **Uso autorizado**: el módulo no sirve para atacar redes de terceros. El
  README concentra el disclaimer legal; la UI no repite gates de laboratorio.
- **Confirmación de inicio**: técnicas activas exigen hold de 1,5 s y
  confirmación de objetivos; el operador es responsable de la autorización.
- **ARP**: `arp.spoof.skip_restore false` siempre. La parada es ordenada, con
  `arp.spoof off` antes de apagar `net.probe`/`net.recon`. Si falla, se avisa y
  se ofrece reintento manual.
- **SIGINT, no `kill -9`**: la app envía `interrupt()` al proceso; systemd usa
  `pkill -INT -x bettercap`. El escalado a SIGKILL solo ocurre como último
  recurso del `ProcessRunner` si el proceso no sale tras el timeout.
- **Loopback y credenciales efímeras**: API en `127.0.0.1` con puerto efímero,
  usuario/contraseña aleatorios por sesión y caplet temporal `0600` en
  directorio `0700`, borrado al quedar listo o al fallar.
- **Sin shell ni texto libre**: los comandos se construyen con un builder
  enumerado y se sanean (`^[a-z][a-z0-9.]*(?: [ -~]{0,200})?$`, sin `;`, `\n`
  ni `\r`). No hay `sh -c`.
- **Memoria acotada**: buffer FIFO de **500** eventos, ventana de **120**,
  truncado a 2048/4096, hosts máx. 512, tags máx. 32, batching de 250 ms.
- **Export opt-in**: OFF por defecto; JSONL `0600`, tope 5 MiB, sin secretos.
  Los eventos crudos no se persisten en Hive.
- **Cierre seguro**: al salir se detiene el plan y el motor, se restaura ARP y se
  desregistra el callback de apagado. La app no deja ejecuciones desatendidas.

## Referencias

- Modelo de datos: [`data-model.md`](data-model.md).
- Decisión de integración: [`ADR 0005`](../../adr/0005-bettercap-rest-integration.md).
- Despliegue y recuperación: [`docs/deployment.md`](../../deployment.md).
- Logs y exportación: [`docs/logging.md`](../../logging.md).
