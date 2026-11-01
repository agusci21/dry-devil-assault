# Feature: Bettercap

## Objetivo

Controlar el motor real de **Bettercap** desde la pantalla táctil de 3,5"
(480x320) de la Raspberry Pi, sin teclado y sin consola interactiva. El motor se
lanza como proceso hijo y se habla con él por su **API REST + WebSocket en
loopback**. El módulo cubre auditoría LAN: descubrimiento, ARP spoofing/ban,
sniffing, DNS spoofing y proxies HTTP/HTTPS.

> ⚠️ **Solo entornos de prueba autorizados.** Las técnicas activas interceptan o
> modifican tráfico. Usa el módulo únicamente en redes propias o con
> autorización escrita. Ver el disclaimer del [`README`](../../../README.md).

El inicio del ataque se confirma con el chevron `>` de la cabecera en la
pantalla de ataques. Por defecto el plan **no tiene corte automático**: dura
hasta que el operador pulse **Detener ataque**. Una duración explícita mayor que
cero sigue programando una auto-parada.
La app **no arranca el motor al abrir el módulo ni al iniciar la aplicación**.

- Requiere `bettercap` >= 2.30.0 en `PATH`, root y al menos una interfaz con
  IPv4.
- Un motor = una interfaz. Un solo motor gestionado por app.
- WiFi managed puede usarse para LAN; el modo monitor no tiene IPv4 y no se
  ofrece como interfaz útil.

## Flujo de usuario

### Navegación y appbar

1. En el panel lateral se elige **Bettercap**. El shell oculta su header para
   esta feature y monta `BettercapPanel`, que trae su propia cabecera
   contextual: menú (`bettercap-app-menu`), chevron `<`, título `Bettercap`,
   chevron `>`, subtítulo `Hosts (N) · <fase>` (en ataques, `Ataques · <fase>`),
   acciones de objetivos (solo en Hosts): **Todos**
   (`bettercap-select-all-targets`) y **tacho** (`bettercap-clear-targets`),
   botón de motor `bettercap-engine-toggle` (play/stop) y apagar
   (`bettercap-power-off`). No hay menú de vistas: el panel aterriza siempre en
   **Hosts** y no lanza ningún proceso.
2. El componente carga interfaces (`ip`), el último borrador saneado de Hive y
   las últimas ejecuciones.
3. El botón de motor arranca el motor con la interfaz preseleccionada (la de la
   ruta por defecto). El repositorio hace el preflight completo y, si todo
   pasa, arranca el proceso y espera readiness. Con el motor vivo, el mismo
   botón ejecuta la parada ordenada.
4. La navegación vigente es **Hosts ⇄ Ataques** con los chevrones `<`/`>`
   (`bettercap-header-prev/next`), ubicados inmediatamente a la izquierda del
   control del motor, como en Nmap: `>` abre `BettercapAttackView` y `<` vuelve
   a Hosts. Las vistas Sesión, Eventos e Historial no tienen ruta en la UI
   vigente: sus archivos se conservan para features futuras. La parada del motor
   se hace desde la cabecera de Bettercap; el shell no tiene un botón global de
   parada.

### Sesión (sin ruta)

La vista **Sesión** existe en el módulo pero no está ruteada desde la UI
vigente. Se conserva para una feature futura: estado del motor, versión
detectada, IPv4/CIDR, gateway, últimas ejecuciones y aviso de restauración ARP
pendiente. La parada del motor se hace desde la cabecera y el historial se
registra en el repositorio aunque la vista no esté montada.

### Hosts

1. El panel monta la vista **Hosts** y la cabecera contextual muestra
   `Hosts (N) · <fase del motor>`; la vista no repite ese contador y no tiene
   acciones manuales de descubrimiento.
2. El descubrimiento es automático: cuando `startEngine` termina en éxito, el
   cubit arranca un bucle permanente. Ya no existen los botones **Descubrir**,
   **Cancelar** ni **Actualizar**, ni un aviso de "descubrimiento finalizado";
   la selección de objetivos se gestiona con toques en la propia lista.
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
7. La vista muestra las alertas de error (con reintento de la lista). No hay
   fila de contador. La lista ocupa todo el alto restante, se ordena por IPv4
   ascendente (sin IPv4 al final) y **no se pagina**: `DdScrollArea` scrollea
   solo si el contenido no cabe.
8. Cada fila muestra el hostname/alias como título y la IPv4 como subtítulo; si
   el host no tiene nombre, la IPv4 es el título. No se muestra la MAC y no hay
   botón de información ni pantalla de detalle.
9. Por defecto `allTargets: true`: **todos los checkboxes de hosts con IPv4 se
   ven marcados en verde**. Tocar una fila la **excluye** (selección explícita
   con el resto); volver a tocarla la incluye. Con selección explícita se puede
   marcar/desmarcar uno o varios, con máximo **16**. La selección se poda cuando
   el host desaparece, con aviso.
10. La cabecera muestra `<` título `>` y, solo en Hosts, **Todos**
    (`bettercap-select-all-targets`, marca todos los checkboxes) y **tacho**
    (`bettercap-clear-targets`, quita todos y deja la selección vacía), antes
    del motor. Las flechas de scroll siguen en su columna de siempre, sin
    moverse. Desde la selección vacía se puede marcar un solo host. La
    navegación a Ataques se hace con el chevron `>` de la cabecera y se
    deshabilita sin objetivos efectivos.

#### Selección y objetivos

```mermaid
flowchart LR
  H[Hosts: tocar filas] -->|sin selección: todos los IPv4| A[Ataques]
  H -->|targetMacs / toggleTarget, máx. 16| A
  A -->|chevron >| E[Ejecución]
  E --> CMD[set targets IPs + setup + módulos]
  E -->|Detener ataque| A
```

- Estado `allTargets` (por defecto `true`): `targetMacs` guarda **solo** la
  selección explícita. Con `allTargets` el plan usa todos los hosts con IPv4.
- La pantalla de ataques resume la selección como `Todos los objetivos (N)` o
  `N objetivos`; no vuelve a seleccionar hosts.
- `targetsMax` (>16) solo aplica a la selección explícita; con
  `implicitTargets` se omite.
- `allTargets`/`targetMacs` **no se persisten**: solo viajan al run como
  snapshot en `targets[]` (todos o los seleccionados).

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

### Eventos (crudo) (sin ruta)

1. La vista se llama **Eventos (crudo)** y no tiene ruta en la UI vigente; se
   conserva para una feature futura y nunca se abre automáticamente.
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

### Ataques (pantalla simplificada)

> **Wizard deprecado.** El asistente de 5 pasos (Entorno, Objetivos, Técnicas,
> Parámetros, Revisión) fue deprecado y desconectado de la UI. El backend de
> ejecución (borrador, validador, comandos, runner, servicios,
> `startPlan`/`stopPlan`) se conserva; solo se retiró la UI del wizard. No hay
> pasos, botones de avance/retroceso ni confirmación sostenida.

1. El chevron `>` de la cabecera (`bettercap-header-next`) abre
   `BettercapAttackView` (`bettercap-view-attack`) con el resumen de objetivos
   efectivos (`Todos los objetivos (N)` o `N objetivos`).
2. Muestra tarjetas de `arp.spoof`, `arp.ban`, `net.sniff`, `dns.spoof`,
   `http.proxy` y `https.proxy`; tocar una alterna la técnica en el borrador
   (`toggleTechnique`). `ARP spoof` y `ARP ban` siguen siendo **mutuamente
   excluyentes** (activar una quita la otra) y ambas requieren gateway. Solo
   `ARP spoof` muestra un aviso de impacto en la conectividad; el disclaimer de
   `ARP ban` queda en el README.
3. Los parámetros son los **valores por defecto del borrador** (duración,
   opciones ARP, puertos, dominios, etc.); la configuración avanzada queda
   pendiente. El resumen de cada tarjeta refleja esos valores. El setup
   `net.recon` + `net.probe` es implícito.
4. El chevron `>` (`bettercap-header-next`) llama a `cubit.startPlan()` cuando
   hay al menos una técnica y el plan no está activo;
   que valida el borrador y arranca el plan. Si una técnica requiere
   configuración no expuesta (DNS sin dominios, puerto de proxy ocupado, gateway
   ausente), el validador devuelve el error y la pantalla lo muestra en
   `DdAlert` sin arrancar.
5. Durante `starting`/`running`/`stopping` la cabecera muestra la fase
   (`Ataques · <fase>`) y el botón **Detener ataque**
   (`bettercap-stop-attack`), que llama a `cubit.stopPlan()`. No se duplica el
   estado ni la parada dentro del cuerpo de la vista.
6. El chevron `<` de la cabecera (`bettercap-header-prev`) vuelve a la
   detección; la selección de objetivos se conserva.
7. Si el plan define una duración mayor que cero, el repositorio del motor
   impone la **auto-parada** con un `Timer` propio. Al vencer ejecuta
   `stopPlan(timeout)` aunque la vista no esté montada y emite
   `planAutoStopped`. Con duración `0` no se programa ningún temporizador.
8. **Detener ataque** apaga los módulos intentados en orden inverso, restaura
   ARP y deja el motor listo. La parada del motor se hace únicamente desde la
   cabecera de Bettercap; el shell no tiene un botón global de parada.

#### Comandos exactos del ataque

```mermaid
sequenceDiagram
  participant R as BettercapPlanRunner
  participant A as API REST

  R->>A: set targets <IPs> (primero, fuera del tracking de módulos)
  R->>A: net.recon on
  R->>A: net.probe on
  alt arp.spoof
    R->>A: set arp.spoof.targets <IPs>
    R->>A: set arp.spoof.forwarding true
    R->>A: arp.spoof on
  else arp.ban
    R->>A: set arp.spoof.targets <IPs>
    R->>A: set arp.spoof.forwarding false
    R->>A: arp.ban on
  end
  R->>A: módulos restantes (net.sniff, dns.spoof, proxies)
  Note over R,A: Parada inversa: arp.spoof off o arp.ban off,<br/>net.probe off, net.recon off
```

- `set targets <IPs>` y `set arp.spoof.targets <IPs>` incluyen **todos los IPv4**
  cuando la selección es «todos», o solo los seleccionados. `set targets` se
  envía **al inicio**, antes del setup y de los módulos. En Bettercap real es una
  variable de entorno consumible por caplets; el parámetro efectivo de las
  acciones ARP sigue siendo `arp.spoof.targets`.
- `set targets` **no es un módulo**: no entra en el tracking de rollback ni en
  los chips de ejecución. Con «todos» sin hosts accionables no se emite (falla
  antes la validación `targets_empty`).
- `arp.spoof`: `set arp.spoof.targets`, `set arp.spoof.forwarding true` y
  `arp.spoof on`.
- `arp.ban`: mismo handler `arp.spoof`, con
  `set arp.spoof.forwarding false` y `arp.ban on` (además fija
  `set arp.spoof.fullduplex false`). `arp.spoof.skip_restore`
  queda en `false` para restaurar las tablas ARP al parar.
- Parada limpia: `https.proxy off`, `http.proxy off`, `dns.spoof off`,
  `net.sniff off`, después `arp.spoof off` **o** `arp.ban off`, y al final
  `net.probe off` + `net.recon off`.
- `arp.ban` **corta la conectividad** de los objetivos mientras esté activo:
  úsalo solo en auditorías autorizadas.

### Historial (sin ruta)

La vista **Historial** no tiene ruta en la UI vigente; la persistencia y las
reglas siguientes siguen activas para features futuras y para el backend.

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
  exportador y sólo arranca el temporizador de auto-parada si hay duración.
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
  ready --> running: ataque iniciado
  ready --> degraded: WS caído y 3 reintentos
  running --> stopping: Detener ataque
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

### Ataque

```mermaid
stateDiagram-v2
  [*] --> idle
  idle --> configuring: editar borrador
  configuring --> configuring: cambiar técnica
  configuring --> starting: chevron > + validación OK
  starting --> running: módulos arriba
  starting --> failed: comando rechazado / rollback
  running --> stopping: Detener ataque
  running --> finished: timeout (sólo con duración > 0)
  running --> failed: motor perdido
  stopping --> finished: módulos off + ARP restaurado
  stopping --> failed: fallo de parada / restauración
  finished --> configuring: elegir otro ataque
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
| `targets_empty` | `InvalidOperation` | `Selecciona al menos un objetivo` | Bloquea el chevron `>`; solo si no hay hosts con IPv4 accionables |
| `techniques_empty` | `InvalidOperation` | `Selecciona al menos una técnica` | Bloquea el chevron `>` (`DdAlert` en Ataques) |
| `gateway_unavailable` / `gateway_missing` | `InvalidOperation` | `La interfaz no tiene gateway; ARP no está disponible` | `DdAlert` en Ataques (aplica a `arp.spoof` y `arp.ban`) |
| `proxy_port_busy` / `port_busy` | `CouldNotExecute` | `Puerto ocupado; elige otro` | `DdAlert` en Ataques |
| `proxy_same_port` | `InvalidOperation` | `Los proxies no pueden usar el mismo puerto` | `DdAlert` en Ataques |
| `plan_duration_invalid` | `InvalidOperation` | `La duración no puede ser negativa` | Bloquea el chevron `>` |
| `dns_domain_invalid` / `dns_domains_empty` | `InvalidOperation` | `Dominio no permitido` / `Selecciona al menos un dominio` | `DdAlert` en Ataques |
| `dns_address_unavailable` | `InvalidOperation` | `Elige una dirección válida para DNS` | `DdAlert` en Ataques |
| `invalid_interface` | `NotFound` | `Elige una interfaz válida con IPv4` | `DdAlert` |
| `bettercap_capture_dir` | `CouldNotExecute` | `No se pudo preparar el directorio de captura` | Aborta si `savePcap`; si solo exporta, aviso |
| `history_save_failed` | `GenericError` | `No se pudo guardar el historial` | Banner, sin bloquear la parada |
| `export_failed` | `GenericError` | `No se pudo exportar eventos` | Aviso, sin abortar el plan |

- Los códigos de objetivos (`targets_max`, `target_stale`, `targets_empty`) no
  cambian: el máximo sigue en **16** para la selección explícita y `targets_empty`
  solo aparece cuando no hay hosts con IPv4 accionables («todos» los cubre).
- `arp.spoof` y `arp.ban` comparten `command_failed`: un fallo al activar
  `arp.ban` se reporta con el mismo código, sin códigos nuevos.
- La exclusividad ARP no genera error: el toggle del borrador retira la otra
  técnica antes de validar.

## Reglas de seguridad

- **Uso autorizado**: el módulo no sirve para atacar redes de terceros. El
  README concentra el disclaimer legal; la UI no repite gates de laboratorio.
- **Confirmación de inicio**: el ataque se arranca desde la pantalla de ataques
  con el chevron `>` de la cabecera; la confirmación sostenida pertenecía al
  wizard deprecado. El operador es responsable de la autorización.
- **ARP**: `arp.spoof.skip_restore false` siempre. `arp.spoof` usa
  `set arp.spoof.forwarding true`; `arp.ban` usa
  `set arp.spoof.forwarding false` + `arp.ban on` y **corta la conectividad**
  de los objetivos mientras esté activo. Son mutuamente excluyentes. La parada
  es ordenada, con `arp.spoof off` / `arp.ban off` antes de apagar
  `net.probe`/`net.recon`. Si falla, se avisa y se ofrece reintento manual.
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

## Pantallas de ataque en curso y eventos

- La cabecera de Bettercap mantiene la navegación previa Hosts ⇄ Ataque y suma
  un **speed dial** con Hosts, En curso, Eventos y Apagar. Ataque no aparece en
  el dial porque sólo se abre cuando hay objetivos seleccionados.
- **En curso** es una pantalla separada de la creación: muestra fase, tiempo
  transcurrido/restante, duración, interfaz, técnicas, objetivos, módulos,
  eventos e inicio de la ejecución.
- Los objetivos se pueden tocar desde En curso; **Aplicar cambios** y
  **Detener** viven en la cabecera (icono guardar y stop). Aplicar detiene y
  reinicia el plan con la nueva lista porque Bettercap no reconfigura los
  módulos en caliente. El tiempo vuelve a cero.
- **Eventos** agrupa por tag en paneles expandibles ordenados por cantidad; cada
  grupo muestra hasta 8 líneas recientes y no sustituye a la vista cruda.
- La pantalla de creación no cambia su comportamiento: al arrancar el plan se
  navega automáticamente a En curso; también se puede abrir desde el speed dial.

## Duración de los ataques

- `durationMinutes = 0` significa **sin límite**: el plan sigue hasta que el
  operador lo detiene desde la cabecera. Es el valor por defecto.
- El validador sólo rechaza duraciones negativas; ya no existe un tope máximo.
- Los borradores v1 se migran a duración `0` (sin corte automático).

## Cobertura del tráfico capturado

Algunos paquetes se ven y otros no por limitaciones reales de la técnica:

- `arp.spoof` sólo afecta IPv4. El tráfico IPv6 de los mismos equipos no pasa
  por la Pi salvo que se seleccione otra técnica.
- Con `arp.spoof.internal = false` (default) sólo se intercepta el tráfico
  objetivo ⇄ gateway; el tráfico entre dos clientes de la LAN no se ve.
- En Wi-Fi en modo gestionado la Pi no ve tramas de otros clientes que no pasan
  por ella; broadcast/multicast y el tráfico del propio equipo sí pueden verse.
- `net.sniff.local = false` excluye el tráfico originado por la Pi y el filtro
  BPF elegido oculta los protocolos que no coinciden.
- El reenvío ARP sobre Wi-Fi puede perder tramas puntuales; es inherente al
  ataque, no un fallo del panel.

## Pantalla de opciones y duración

Después de elegir técnicas, el chevron `>` abre la pantalla **Opciones**. Ahí
viven la duración y las opciones avanzadas; el cuerpo sólo informa y permite
elegir valores, mientras iniciar/detener/aplicar siguen en la cabecera.

- **Duración**: selector `< valor >` con presets de 1, 2, 5, 10, 20, 30, 45 min,
  1 h, 2 h, 3 h, 4 h, 6 h, 8 h y 12 h. `0` = **Sin límite** (default). Una
  duración mayor que cero programa la auto-parada.
- Opciones ARP y captura:

- **Incluir tráfico interno de la LAN** (`arp.spoof.internal`, default `true`).
- **Excluir IP del dispositivo** (`arp.spoof.whitelist` + filtrado del propio
  objetivo, default `true`).
- **Intervalo ARP**: Normal 1000 ms, Súper agresivo 250 ms, Sigiloso 3000 ms.
- **Desactivar ahorro de energía Wi-Fi** (sólo interfaz wireless, default `true`).
- **Captura ligera** (`net.sniff.verbose=false`, filtro `not arp` si no hay otro,
  sin PCAP; default `true`).

`arp.spoof.fullduplex` queda fijo en `true` y `arp.spoof.forwarding` en `true`;
no se muestra UI extra para evitar ruido.
