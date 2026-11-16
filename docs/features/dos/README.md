# Feature: DoS (pruebas de denegación de servicio autorizadas)

> **Uso autorizado únicamente.** Este módulo se usa contra redes propias, de un
> cliente que contrató la auditoría o réplicas de laboratorio. La
> responsabilidad del alcance es del operador.

## Estado actual

**Backend real L4, L7 y recursos con opciones avanzadas, SDUI/control API y
entrada híbrida, 2026-11-13.** Están implementados el modelo de dominio, el
catálogo de las 18 técnicas, los builders de argv, `DosService` real,
`DosToolProbe`, `DosRepository`, `DosProcessSupervisor`,
`DosHistoryRepository` con Hive, el `DosCubit`, la pantalla local `DosPanel` y
el registro en DI/shell.

- **Ejecución real para `DosFamily.transport`, `DosFamily.application` y
  `DosFamily.resource`:**
  `syn_flood`, `udp_flood` e `icmp_flood` con `hping3`; `tcp_connect_flood`
  con `nping` (paquete `nmap`); `http_flood` con `siege`; `slowloris`,
  `slow_read` y `slow_post` con `slowhttptest`; `dhcp_starvation` con
  `yersinia`, `arp_flood` con `arping`, `mac_flood` con `macof` y
  `tcp_exhaustion` con `nping`.
- **Opciones avanzadas L4:** `flood`, `randSource`, `portSweep`, `tcpFlag`
  (`syn`/`ack`/`fin`/`rst`/`push`/`urg`/`xmas`/`ymas`), `dataSize`, `ttl`,
  `sourcePort`, `window`, `fragment` y `tos` en `hping3`; `sourceIp`,
  `sourcePort`, `ttl` y `dataLength` en `nping`.
- **Opciones L7:** `port` (80/443), `path` (`/`, `/login`, `/api`, `/search`),
  `tls` (compone `https://`), `concurrency`, `rate` (conn/s), `interval` y
  `duration`. El puerto se elige a mano: activar `tls` no cambia 80→443.
- **Opciones de recursos:** `interface` para DHCP/ARP/MAC, `count` para
  `arp_flood`/`mac_flood`/`tcp_exhaustion`, `interval` para ARP y
  `port`/`rate` para el agotamiento TCP. `duration` no se pasa al binario: el
  supervisor corta la sesión al vencer, igual que en `macof`/`yersinia`.
- **SDUI y control API implementados:** `dos.capabilities`, `dos.start`,
  `dos.stop` y `dos.history`, más la pantalla remota `dos` en el menú.
- **Entrada híbrida:** `DdEditableValue`, steppers/spinners con edición manual y
  edición directa de cada octeto/byte de IP/MAC al tocarlo (sin lápiz ni diálogo
  de dirección completa).
- **Historial con opciones:** `DosRunRecord.options` guarda los flags y
  parámetros primitivos (L4, L7 y recursos: `path`, `concurrency`, `interval`,
  `tls`, `rate`, `interface`, `count`, `port`), sin payloads.
- **IP objetivo por defecto:** la primera IPv4 local no loopback/link-local, con
  preferencia RFC1918; fallback `127.0.0.1` (o `192.168.1.1` en amplificación).
  No pisa una edición manual del operador.
- **Sin switch de riesgo ni de autorización:** no existe
  `highRiskAcknowledged` en DoS ni checkbox de autorización en Router Audit. La
  autorización se declara en el `README` raíz y la acción `Iniciar` en el app
  bar es la confirmación.
- Las familias inalámbrico y amplificación siguen declaradas en el
  catálogo, pero quedan **deshabilitadas** con
  `DosTechniqueCatalog.pendingBackendReason` (`Backend pendiente para esta
  familia.`).
- El probe real usa `id -u` y `which` para `hping3`, `nping`, `siege`,
  `slowhttptest`, `yersinia`, `arping` y `macof`, con versión tolerante
  (`--version`/`-v`/`-V` y `-h` para `slowhttptest`/`macof`, que puede no
  soportar un flag de versión). Un binario ausente es un estado normal, no un
  fallo.
- Root es requisito de las cuatro técnicas L4, de las cuatro de recursos y de
  las de inalámbrico; las L7 solo requieren objetivo/URL. `hping3`, `nping`,
  `siege`, `slowhttptest`, `yersinia`, `arping` o `macof` pueden no estar
  instalados; en ese caso sus técnicas aparecen deshabilitadas con el motivo.
- El supervisor mantiene **una sola sesión**, limita la consola a 20 líneas/s,
  corta por duración y detiene con `interrupt()` (SIGINT). `DosRepository`
  arranca con `IDetachedProcessRunner.startDetached` cuando está disponible
  (`setsid`, sin `-w`) y envía las señales al grupo de procesos con
  `Process.killPid(-pid, signal)`; si no, usa `IProcessRunner.start` y señales
  directas. Así no quedan workers huérfanos de `siege`/`slowhttptest`. Si el
  proceso no sale en 3 s, fuerza SIGKILL con `forceKill()` y espera 1 s más. El
  total (4 s) queda dentro del timeout de 5 s de `AppShutdownCoordinator`.
- El historial persiste en la caja Hive `dos_history`, con retención de 50
  registros y lectura tolerante (`DosRunRecord.fromJson`).
- No se exponen payloads en logs ni en el historial.
- **Limitaciones vigentes:** la UI local acepta solo IPv4 en el objetivo (no
  hostname ni vhost); SDUI y control API sí aceptan un host. Activar `tls` no
  autoconmuta el puerto: el operador elige 443 a mano.
- **Provisioning:** `SoftwareToolId` incluye `hping3`, `nping` (paquete `nmap`),
  `siege`, `slowhttptest`, y las opcionales de recursos `yersinia`, `arping`
  (paquete `iputils-arping`) y `macof` (paquete `dsniff`). `setup_dry_devil.sh`
  las instala y `packaging/DEBIAN/control` las suma a `Recommends` o `Suggests`
  (no a `Depends`). Faltar una herramienta opcional no impide arrancar: solo
  deshabilita sus técnicas. Las herramientas de inalámbrico y amplificación
  siguen pendientes.

`MockDosService` sigue en el árbol como referencia/smoke, pero **ya no se
registra en producción**: `IoC` inyecta `DosService`. Ver [`plan.md`](plan.md)
para el alcance de inalámbrico y amplificación.

## Flujo de usuario

1. El operador elige la familia (L4, L7, recursos, inalámbrico o amplificación).
2. El catálogo filtra las técnicas. Inalámbrico y amplificación aparecen
   deshabilitadas con el motivo; dentro de transporte, aplicación y recursos,
   una técnica se deshabilita si falta root o el binario.
3. Se configura el objetivo. Para L4 es una IP y, cuando aplica, un puerto;
   para L7, la misma IP con puerto HTTP(S), ruta y `tls`. En recursos se elige
   la interfaz y, para `arp_flood`/`tcp_exhaustion`, la IP objetivo (DHCP y MAC
   flood no usan IP). La IP arranca en la IP local detectada (RFC1918 si hay);
   si el operador la edita, la detección no la vuelve a pisar.
4. Se ajustan los parámetros declarativos (`DosParamSpec`): para L4, duración,
   tasa y, en **Opciones avanzadas**, los flags de la sección
   [Builders y seguridad](#builders-y-seguridad); para L7, puerto, ruta, TLS,
   concurrencia, tasa (conn/s), intervalo y duración; para recursos, interfaz,
   cantidad, intervalo y, en `tcp_exhaustion`, puerto y tasa.
5. La confirmación muestra técnica, objetivo, ruta, TLS, intervalo, duración,
   tasa, flags activos, interfaz y el nivel de riesgo. La advertencia de uso autorizado vive en este
   README, no se duplica en la UI, y no hay switch de aceptación de riesgo: la
   acción `Iniciar` en el app bar es la confirmación.
6. La ejecución real muestra la consola en vivo y el estado; la acción
   `Detener` vive en el app bar, no en el cuerpo ni en el footer. El supervisor
   corta con SIGINT y, si hace falta, fuerza SIGKILL dentro de los 4 s de gracia
   (por debajo del timeout de 5 s del apagado); el corte por duración también
   termina la sesión.
7. Al terminar queda un registro en el historial Hive **sin payloads**, con los
   flags y parámetros operativos en `options`.

## Cadena de responsabilidades

```mermaid
flowchart TD
    UI[DosPanel<br/>UI local] --> C[DosCubit]
    C --> S[IDosService<br/>DosService]
    S --> CAT[DosTechniqueCatalog]
    CAT --> SPEC[DosTechniqueSpec]
    CAT --> AVAIL[DosTechniqueAvailability]
    CAT -->|builderFor| B[IDosArgvBuilder]
    B --> ARGV[List String argv]
    S --> SUP[DosProcessSupervisor]
    SUP --> R[IDosRepository<br/>DosRepository]
    R --> RUN[IProcessRunner]
    R --> PROBE[IDosToolProbe<br/>DosToolProbe]
    S --> HR[IDosHistoryRepository<br/>DosHistoryRepository]
    HR --> HIVE[(Hive dos_history<br/>HiveDosHistoryStore)]
    SDUI[SDUI dos_ui_screen] --> S
    API[Control API dos.*] --> S
```

`DosService` orquesta el catálogo, el probe, los builders, el supervisor y el
historial. `DosRepository` es el límite de I/O de procesos y capacidades;
`DosHistoryRepository` lo es de persistencia. SDUI y la control API entran por
el mismo `IDosService`, no por el cubit.

## Estados del wizard

```mermaid
stateDiagram-v2
    [*] --> loadingCapabilities
    loadingCapabilities --> selectingFamily: capacidades listas
    loadingCapabilities --> failed: error de capacidades
    selectingFamily --> selectingTechnique: familia elegida
    selectingTechnique --> configuringTarget: técnica elegida
    configuringTarget --> configuringParams: objetivo válido
    configuringParams --> confirming: parámetros válidos
    confirming --> configuringParams: editar
    confirming --> running: Iniciar (app bar)
    running --> finished: completed
    running --> failed: failed / error de arranque
    running --> finished: cancelled / interrupted
    finished --> selectingFamily: nuevo
    failed --> selectingFamily: reintentar
```

`DosOutcome` distingue `none`, `completed`, `failed`, `cancelled` e
`interrupted`. Una única sesión puede estar activa; el segundo `start` se
rechaza.

## Errores

| Falla | `AppError` | UI |
|---|---|---|
| Técnica desconocida | `InvalidOperation('dos_unknown_technique')` | `DdAlert` y sin ejecución |
| Objetivo vacío o inválido | `InvalidOperation('dos_invalid_target')` | Campo marcado, avance deshabilitado |
| Puerto fuera de rango | `InvalidOperation('dos_invalid_port')` | `DdAlert` con el campo |
| Tasa inválida | `InvalidOperation('dos_invalid_rate')` | `DdAlert` |
| Concurrencia inválida | `InvalidOperation('dos_invalid_concurrency')` | `DdAlert` |
| Duración inválida | `InvalidOperation('dos_invalid_duration')` | `DdAlert` |
| Intervalo inválido | `InvalidOperation('dos_invalid_interval')` | `DdAlert` |
| Ruta HTTP inválida | `InvalidOperation('dos_invalid_path')` | `DdAlert` |
| Interfaz inválida/ausente | `InvalidOperation('dos_invalid_interface')` | Selector deshabilitado con motivo |
| BSSID/cliente inválido | `InvalidOperation('dos_invalid_bssid' / 'dos_invalid_client')` | `DdAlert` |
| Fuente spoofeada inválida | `InvalidOperation('dos_invalid_spoof_source')` | `DdAlert` |
| Payload no permitido | `InvalidOperation('dos_invalid_payload')` | Selector restringido a la allowlist |
| Cantidad inválida | `InvalidOperation('dos_invalid_count')` | `DdAlert` |
| Familia sin backend | `InvalidOperation('dos_family_pending_backend')` | Técnicas de la familia deshabilitadas con el motivo |
| Binario ausente | `DosTechniqueAvailability.unavailable` | Técnica deshabilitada con motivo |
| Falta root | `DosTechniqueAvailability.unavailable` | Técnica deshabilitada con motivo |
| Falta modo monitor | `DosTechniqueAvailability.unavailable` | Instructivo y bloqueo |
| Técnica no disponible al iniciar | `CouldNotExecute('dos_unavailable', details: motivo)` | Consola con el motivo |
| Sesión activa | `CouldNotExecute('dos_session_already_running')` | Aviso, no inicia otra |
| Confirmación ausente | `InvalidOperation('dos_confirmation_required')` | Bloqueo del `start` |
| Bandera TCP inválida | `InvalidOperation('dos_invalid_tcpFlag')` | `DdAlert` y avance deshabilitado |
| Datos/TTL/puerto origen/ventana/TOS inválidos | `InvalidOperation('dos_invalid_dataSize' / 'dos_invalid_ttl' / 'dos_invalid_sourcePort' / 'dos_invalid_window' / 'dos_invalid_tos')` | `DdAlert` con el campo |
| IP de origen o payload nping inválidos | `InvalidOperation('dos_invalid_sourceIp' / 'dos_invalid_dataLength')` | `DdAlert` con el campo |
| Sin sesión activa al detener | `InvalidOperation('dos_no_active_session')` | Aviso, no hay nada que detener |
| El proceso no arranca | `CouldNotExecute('dos_start_failed')` | Consola con error |
| El proceso falla o sale con código ≠ 0 | `dos_process_failed` en el evento/registro | Resultado `failed` con el código |

Los builders emiten `dos_invalid_<campo>`. `DosService` añade
`dos_unknown_technique`, `dos_family_pending_backend`, `dos_unavailable` y
`dos_confirmation_required`; el supervisor y el repositorio aportan
`dos_session_already_running`, `dos_start_failed` y `dos_process_failed`.

La SDUI y la control API traducen los `AppError` remotos al mismo texto en
español que la UI local (`dosErrorMessage`, Dart puro en
`lib/modules/dos/entities/dos_error_text.dart`); nunca muestran códigos `dos_*`
ni `details` de infraestructura. Una sesión iniciada desde la UI local se puede
detener desde remoto: al abrir la pantalla SDUI, `activeSessionId` la deja en
estado `running` con la acción `Detener`.

## Catálogo v1

| Familia | Técnicas | Estado |
|---|---|---|
| Transporte | `syn_flood`, `udp_flood`, `icmp_flood`, `tcp_connect_flood` | **Backend real** |
| Aplicación | `http_flood`, `slowloris`, `slow_read`, `slow_post` | **Backend real** |
| Recursos | `dhcp_starvation`, `arp_flood`, `mac_flood`, `tcp_exhaustion` | **Backend real** |
| Inalámbrico | `deauth_flood`, `auth_flood`, `beacon_flood` | Declaradas; backend pendiente |
| Amplificación | `dns_amplification`, `ntp_amplification`, `memcached_amplification` | Declaradas; backend pendiente |

Defaults conservadores: **duración 30 s**, **tasa 100 pps** (conn/s en L7),
**concurrencia 10**. El operador puede subirlos hasta los máximos de validación
del catálogo (**1.000.000 pps** y **86.400 s**); no hay topes de producto más
allá de esos límites.

## Builders y seguridad

- Cada builder devuelve `Result<List<String>>`: argv como tokens separados,
  nunca una cadena para un shell.
- En hping3 `flood=true` emite `--flood` e **ignora la tasa**; sin flood la
  tasa se traduce a `-i u<microsegundos>`.
- `portSweep=true` emite `-p ++1` e **ignora el puerto fijo**. `tcpFlag`
  reemplaza al `-S` por defecto: `syn`→`-S`, `ack`→`-A`, `fin`→`-F`,
  `rst`→`-R`, `push`→`-P`, `urg`→`-U`, `xmas`→`-X`, `ymas`→`-Y`.
- `randSource=true` agrega `--rand-source` y solo existe en las tres técnicas
  `hping3`; `tcp_connect_flood` no lo expone. Los valores `0` de `ttl`,
  `dataSize`, `sourcePort`, `window`, `tos` y `dataLength` significan «valor del
  sistema» y no emiten flag.
- Los conflictos se resuelven igual en la UI y en el camino remoto, y la vista
  previa muestra el argv que se ejecuta.
- `tcp_connect_flood` usa `nping --tcp-connect -p <puerto> --rate <tasa>
  --count <rate × duración>`; el `--count` se acota a 1..10.000.000 para que la
  prueba no termine a los 5 paquetes.
- L7 no acepta una URL libre: se compone `http(s)://<target>:<port><path>` a
  partir de `port`, `path` (choices `/`, `/login`, `/api`, `/search`) y `tls`.
  `http_flood` ejecuta `siege -c <concurrencia> -t <duración>S -b <url>`.
- `slowhttptest` usa `-H|-X|-B -c <concurrencia> -r <rate> -i <intervalo> -l
  <duración> -u <url>`, **sin** `-p` de puerto. El supervisor también corta por
  duración.
- Límites L7: la UI local compone la URL con IPv4 (sin hostname/vhost) y `tls`
  solo cambia el esquema, no el puerto; para HTTPS hay que elegir 443.
- Recursos: `yersinia dhcp -attack 1 -interface <iface>` (DHCP, sin IP),
  `arping -U -q -c <count> -i <interval> -I <iface> <host>` (ARP),
  `macof -i <iface> -n <count>` (MAC/CAM, sin IP) y
  `nping --tcp-connect -p <port> --rate <rate> -c <count> <host>` (agotamiento
  TCP). `duration` no se emite al binario: la corta el supervisor. DHCP/ARP/MAC
  exigen interfaz y root; `tcp_exhaustion` solo root.
- Amplificación no acepta hex libre: un `payload` de tipo payload elige
  `dns_any`, `ntp_monlist` o `memcached_stats` y el builder emite `-E` con una
  ruta simulada (`dry-devil-payloads/<payload>.bin`). La familia sigue
  deshabilitada; no se materializan payloads ni se persisten.
- El objetivo de amplificación es el resolver/amplificador; `spoofSource` es la
  víctima.
- No se escriben payloads, credenciales ni rutas locales en logs ni en el
  historial. El historial sí guarda el objetivo, los parámetros operativos
  (puerto, tasa, duración, interfaz, BSSID y `spoofSource` cuando apliquen) y
  los flags primitivos de L4/L7/recursos en `DosRunRecord.options`.

## Guía rápida: impacto y puerto

No hay una técnica «universalmente más devastadora»: el impacto depende del
cuello de botella del objetivo (CPU, conntrack/NAT, enlace o servicios).

| Técnica | Cuello de botella típico | Puerto por defecto | Tasa máxima del catálogo |
|---|---|---|---|
| `syn_flood` | CPU y tabla de conntrack del router/NAT | TCP 80 | 1.000.000 pps |
| `udp_flood` | Enlace y servicios UDP | UDP 53 | 1.000.000 pps |
| `icmp_flood` | CPU/enlace si ICMP no está filtrado | sin puerto | 1.000.000 pps |
| `tcp_connect_flood` | Sockets y conntrack con handshake completo | TCP 80 | 1.000.000 pps solicitados; `nping` suele quedar por debajo |
| `http_flood` | Workers/conexiones y ancho de banda web | TCP 80 | concurrencia 1..1000; duración controlada |
| `slowloris` | Pool de workers/conexiones del servidor | TCP 80 | 10.000 conn/s; intervalo 1..300 s |
| `slow_read` | Buffers y conexiones retenidas | TCP 80 | 10.000 conn/s; intervalo 1..300 s |
| `slow_post` | Workers y ancho de banda del servidor | TCP 80 | 10.000 conn/s; intervalo 1..300 s |

La configuración más agresiva disponible hoy en la app es un **SYN flood contra
el gateway** con `flood` (sin pausa, ignora la tasa) o con una tasa alta
(**1.000.000 pps**), puerto **80** (o **443** si el panel administrado usa
HTTPS) y una duración controlada. No garantiza la caída: `--flood` depende del
kernel, el enlace y el hardware del equipo auditor, y la Pi Zero 2 W o el
portátil pueden saturarse antes que el objetivo.

El puerto **80** es el default de SYN y TCP connect, no una regla mágica: un
puerto abierto suele consumir más estado (conexiones half-open o completas) que
uno cerrado. UDP usa **53** por defecto; UDP/80 solo tiene sentido si hay un
servicio UDP escuchando ahí.

Cómo medir en la red auditada:

1. Tomar una línea base (pérdida, latencia, CPU y estado del panel del router).
2. Empezar con una tasa baja y una duración corta.
3. Observar pérdida, latencia y respuesta del panel; subir la tasa por pasos.
4. Registrar cada escalón en el historial.

El ataque más agresivo no siempre es el que más paquetes manda: saturar el
propio enlace o la Pi puede hacer que el router ni se entere. El origen
aleatorio por paquete (`--rand-source`) es una opción avanzada que puede generar
tormentas ARP y respuestas hacia terceros; ver
[`technical-debt.md`](technical-debt.md) §1.

## Por qué un SYN flood al router puede no cortar Internet

Un SYN flood contra la IP LAN del router y su puerto 80/443 **no garantiza**
tumbar el forwarding NAT ni el enlace WAN: solo presiona ese servicio o plano de
control. El router puede seguir enrutando paquetes aunque su panel HTTP esté
saturado.

- **La tasa es un objetivo, no una garantía.** Una Pi Zero 2 W o un portátil por
  Wi-Fi no alcanzan 1.000.000 pps reales: el cuello de botella es la CPU, la NIC
  o el propio Wi-Fi del equipo auditor.
- **La tasa conservadora por defecto (100 pps) no busca tumbar nada.** Para un
  esfuerzo real usá `Opciones avanzadas` → `Flood` o una tasa alta, ejecutá como
  root y, si se puede, usá Ethernet en lugar de Wi-Fi.
- **Verificá el target:** la IP LAN del router (p. ej. `192.168.1.1`), no la IP
  local del dispositivo; puerto 80/443; el proceso real con
  `pgrep -af 'hping3|nping'`; la interfaz con `ip -s link`; y los logs de la app.
- **`--rand-source` en una LAN compartida puede causar tormentas ARP.** No lo
  uses a ciegas: afecta a otros equipos del segmento, no solo al objetivo.
- **Si el router tiene protección u offload, puede seguir navegando.** Eso no es
  un fallo del código ni una garantía de caída: es el comportamiento esperado de
  un equipo con hardware o mitigaciones dedicadas.
- **Para cortar Internet desde la LAN** puede hacer falta saturar el enlace WAN o
  el data plane, o usar otro vector (inalámbrico/ARP); un flood a un puerto de
  gestión L4 no lo garantiza.

## Qué falta

El apagado global ya está cubierto: `DosProcessSupervisor.dispose()` se registra
en `IAppShutdownCoordinator`; si hay una sesión activa la detiene con SIGINT y
fuerza SIGKILL dentro del timeout de 5 s.

1. Backend real de las familias inalámbrico y amplificación; hoy están
   declaradas y deshabilitadas con `Backend pendiente para esta familia.`. Sus
   herramientas (`mdk4`, `aireplay-ng`) también siguen pendientes de
   provisioning.
2. Cobertura de las opciones de los binarios de esas familias cuando exista
   backend. La cobertura de L4/L7, la de recursos y la entrada híbrida ya están
   implementadas; ver [`technical-debt.md`](technical-debt.md) §2 y §3.
3. Objetivo con hostname/vhost en la UI local (hoy solo IPv4) y autoconmutación
   de puerto al activar TLS; ver [`technical-debt.md`](technical-debt.md) §5 y
   §6.

## Control API

Las cuatro operaciones comparten `IDosService` con la UI local y se registran
bajo el label `dos`:

| Acción | Argumentos principales | Salida |
|---|---|---|
| `dos.capabilities` | — | root, herramientas/versiones, interfaces, monitor y sesión activa |
| `dos.start` | `technique` obligatorio y `target` obligatorio según la técnica; `port`, `rate` (pps o conn/s), `duration`, `dataSize`, `ttl`, `sourcePort`, `window`, `tos`, `dataLength`, `path`, `concurrency`, `interval`, `interface`, `count`; `flood`, `randSource`, `portSweep`, `fragment`, `tls` (bool); `tcpFlag`, `sourceIp`; `confirmed` obligatorio `true` | `sessionId`, `pid`, `startedAt`, `techniqueId`, `target` |
| `dos.stop` | — (detiene la sesión activa) | `outcome`, `exitCode` |
| `dos.history` | `limit` (int, default 20) | registros sin payload, con `options` |

`dos.capabilities` responde también en el daemon headless. `dos.start` sin
`confirmed=true` devuelve `dos_confirmation_required`; no hay un flag de
aceptación de riesgo aparte. La pantalla remota `dos` replica el flujo de la UI
local (técnica L4/L7/recursos, objetivo, interfaz, parámetros, confirmación,
consola, `Detener` en el app bar e historial). A diferencia de la UI local,
`target` acepta hostname.

## Entrada híbrida

- Cada campo de valor se ajusta con `DdNumberStepper`/`DdNumberSpinner` (con
  repetición acelerada) y también se edita a mano con `DdEditableValue`.
- El selector de IP y el de MAC editan cada octeto/byte directamente al tocar su
  valor; no hay lápiz ni diálogo de dirección completa. La validación es la
  misma en ambos caminos (flechas y edición manual).
- El teclado es opcional: el flujo 100 % táctil sigue existiendo y no se exige
  ningún campo de texto como único mecanismo.
- El patrón se usa en DoS, Nmap, Hashcat, Handshake, Vulnerabilidades, Settings y
  los selectores de IP/MAC.

## Cómo probar

Requisitos: ejecutar como **root** y tener instalados `hping3` (SYN/UDP/ICMP),
`nmap`/`nping` (TCP connect y agotamiento TCP), `siege` (HTTP flood),
`slowhttptest` (slowloris/slow read/slow post) y, para recursos, `yersinia`,
`arping` (paquete `iputils-arping`) y `macof` (paquete `dsniff`). El target de
campo corre la app como root; en el portátil, sin root, las técnicas que lo
requieren aparecen deshabilitadas (las L7 no requieren root).

1. Abrir el shell y elegir **DoS** en el menú (ventana 480x320 o
   `DRY_DEVIL_WINDOW_WIDTH/HEIGHT` para emular el LCD).
2. Elegir **Transporte**, **Aplicación** o **Recursos** y una técnica. Solo
   inalámbrico y amplificación aparecen deshabilitadas con `Backend pendiente
   para esta familia.`.
3. Comprobar que el objetivo arranca en la IP local detectada (no loopback) y
   que editar la IP a mano sobrevive a un cambio de paso.
4. Configurar una prueba corta a `127.0.0.1` con duración y tasa bajas y, en
   TCP/UDP, un puerto local. Confirmar con la acción `Iniciar` del app bar (no
   hay switch de autorización ni de riesgo).
5. En **Opciones avanzadas**, probar `--flood` (la tasa se ignora),
   `--rand-source` (solo hping3), `-p ++1` (puerto rotativo) y `tcpFlag = xmas`
   (`-X`). Verificar los flags activos en la confirmación.
6. En **Aplicación**, probar `http_flood` contra un servidor local con ruta
   `/`, `tls` apagado y concurrencia baja; verificar `siege -c … -t …S -b …`.
   Luego probar `slowloris` y comprobar `slowhttptest -H -c -r -i -l -u`. La
   confirmación debe mostrar ruta, TLS e intervalo. Para HTTPS, activar `tls` y
   elegir el puerto 443 a mano.
7. En **Recursos**, probar `arp_flood` contra un host de laboratorio con
   interfaz y `count` bajos y verificar `arping -U -q -c … -i … -I …`; probar
   `mac_flood`/`dhcp_starvation` con la interfaz local (`macof -i … -n …`,
   `yersinia dhcp -attack 1 -interface …`) y `tcp_exhaustion` contra un servidor
   local con `nping --tcp-connect`. DHCP/ARP/MAC pueden afectar al segmento:
   usalos solo en el laboratorio autorizado.
8. `Iniciar` (app bar) debe mostrar la consola real con líneas acotadas a 20/s.
   Probar la acción `Detener` también en el app bar y verificar que no queden
   procesos ni workers:
   `pgrep -af 'hping3|nping|siege|slowhttptest|yersinia|arping|macof'`.
9. Dejar terminar otra prueba por duración y comprobar que el historial aparece
   tras reiniciar la app (caja Hive `dos_history`, máximo 50 registros, sin
   payloads, con `options`).
10. Desde SDUI/control API: `dos.capabilities`, `dos.start` con
    `confirmed=true`, `dos.stop` y `dos.history`; la pantalla remota `dos` debe
    replicar el flujo y `Detener` debe cortar el mismo proceso.

> Los switches de aceptación de riesgo/autorización se eliminaron de DoS
> (`highRiskAcknowledged`) y de Router Audit (`acknowledged`). La autorización
> se declara en el `README` raíz y la acción `Iniciar` en el app bar es la
> confirmación.
