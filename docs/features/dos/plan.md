# Plan: módulo DoS (pruebas de denegación de servicio autorizadas)

> Estado: **L4, L7, recursos e inalámbrico v1 implementados con opciones
> avanzadas, SDUI/control API y entrada híbrida; amplificación planificada**.
> Este documento es el plan de ejecución para el pipeline
> `explore → planner → implementer → headless-reviewer + sdui-reviewer`.
> No autoriza por sí mismo el uso contra terceros: todo ensayo debe ocurrir en
> redes propias, de un cliente que contrató la auditoría o en réplicas de
> laboratorio.
>
> **Implementado al 2026-11-16:** `DosService` real en IoC (sustituye a
> `MockDosService`), probe con `id -u` + `which`/versión de `hping3`, `nping`,
> `siege`, `slowhttptest`, `yersinia`, `arping`, `macof`, `mdk4` y `aireplay-ng`,
> ejecución de `syn_flood`, `udp_flood`, `icmp_flood`, `tcp_connect_flood`,
> `http_flood`, `slowloris`, `slow_read`, `slow_post`, `dhcp_starvation`,
> `arp_flood`, `mac_flood`, `tcp_exhaustion`, `deauth_flood`, `auth_flood` y
> `beacon_flood`, `DosProcessSupervisor` con sesión única, throttle de 20
> líneas/s, corte por duración y detención (SIGINT → 3 s → SIGKILL → 1 s),
> historial Hive `dos_history` con retención de 50 registros, flags L4
> avanzados (`flood`, `randSource`, `portSweep`, `tcpFlag`, `dataSize`, `ttl`,
> `sourcePort`, `window`, `fragment`, `tos`), opciones L7 (`port`, `path`, `tls`,
> `concurrency`, `rate`, `interval`, `duration`), parámetros de recursos
> (`interface`, `count`, `interval`, `port`, `rate`) e inalámbrico v1
> (`interface`, `bssid`, `client`, `duration`), `MonitorModeManager` con lease
> runtime, arranque en sesión propia (`setsid`/PGID) con señales al grupo,
> provisioning de las herramientas, operaciones `dos.*`, pantalla SDUI `dos` y
> entrada híbrida en los controles de valor. El objetivo por defecto es la IP
> local detectada. No hay switch de autorización/riesgo: la autorización vive en
> el README raíz.
>
> **Pendiente:** backend de amplificación/reflection y su ayuda avanzada,
> opciones avanzadas de inalámbrico (canal/hopping/pps y `mdk4 d`) y verificación
> en hardware. El supervisor se registra en `IAppShutdownCoordinator` y fuerza
> SIGKILL dentro del timeout de 15 s, que también cubre la restauración del
> monitor.

## 1. Objetivo

Añadir a Dry Devil un módulo **DoS** único y extensible que permita seleccionar
una técnica de denegación de servicio de un catálogo, configurar el objetivo y
los parámetros, ejecutarla con confirmación explícita, ver su salida en vivo y
detenerla en cualquier momento. Debe funcionar en la UI local (480x320,
touch-first), por SDUI y por la control API/daemon headless.

### Decisiones fijas del operador

| Tema | Decisión |
|---|---|
| Vectores v1 | L4 (SYN/UDP/ICMP), L7 (HTTP flood, slowloris, slow read), agotamiento (DHCP, ARP/MAC, conexiones TCP) e inalámbrico (deauth/auth/beacon). Amplificación/reflection (DNS/NTP/memcached) queda planificada. |
| Motor | Envolver **binarios del sistema**; no se implementan floods nativos en Dart. |
| Salvaguardas | **Solo confirmación explícita.** Sin topes de producto adicionales; los máximos de validación del catálogo son 1.000.000 pps y 86.400 s. Sí: pantalla de confirmación, acción `Detener` en el app bar, cancelación real (SIGINT → 3 s → SIGKILL → 1 s al PGID), cleanup al salir y registro en historial. |
| Alcance remoto | **Paridad completa desde el inicio**: `FeatureOption`, `app_shell`, `UiScreenRegistry`, `OperationRegistry` y ambos composition roots. |
| Tests | No se escriben salvo pedido explícito; queda un paso final opcional de gate. |
| Cobertura de opciones | Toda opción operativa del binario debe ser seleccionable desde UI/SDUI; las avanzadas van en `Opciones avanzadas`. |
| Entrada de valores | Steppers + edición manual; el teclado es opcional. |

### No objetivos

- No se implementan exploits ni bypass de autorización.
- No se automatiza el descubrimiento de amplificadores abiertos en Internet.
- No se capturan paquetes ni se escanea el espectro desde este módulo: DoS no
  abre captura, no elige canal ni hace channel hopping. Inalámbrico activa y
  restaura el modo monitor bajo un lease, únicamente para inyectar; el BSSID lo
  aporta el operador.
- No se persisten payloads ofensivos completos en el historial.

## 2. Principios de diseño

1. **Catálogo, no switch gigante.** Toda técnica es un `DosTechniqueSpec`
   declarativo (familia, binario, requisitos, parámetros, defaults, riesgo y
   constructor de argv). La UI y la SDUI se renderizan desde el catálogo.
   Agregar una técnica nueva = una entrada + un builder, sin tocar pantallas.
2. **Una sola sesión DoS activa** en toda la app. Evita saturar la Pi Zero 2 W,
   colisiones de interfaz y procesos huérfanos.
3. **La app no esconde el riesgo.** La confirmación muestra técnica, objetivo,
   duración, tasa y el nivel de riesgo. La advertencia de uso autorizado vive en
   el README/ayuda remota y no se duplica en la UI.
4. **Degradación limpia.** Si falta el binario, la técnica aparece deshabilitada
   con el motivo (`AppError.NotFound`), no rompe el catálogo.
5. **Nada de shell.** argv como lista, allowlist por técnica y validación de
   tipos/rangos antes de lanzar (`IProcessRunner` no usa shell).
6. **Cleanup obligatorio.** `stop()` en dispose, cambio de feature, cierre de la
   app y cancelación remota. `DosRepository` arranca con
   `IDetachedProcessRunner.startDetached` (`setsid`, sin `-w`), el proceso lidera
   su propio grupo (PGID = PID) y las señales van al PGID: SIGINT, espera de 3 s
   y SIGKILL, con 1 s adicional de gracia. Los workers de `siege`/`slowhttptest`
   no quedan huérfanos.

## 3. Arquitectura

```mermaid
flowchart TD
    UI[DosPanel<br/>wizard touch] --> C[DosCubit]
    C --> UC[Caso de uso DoS<br/>StartDosAttack / StopDosAttack /<br/>CheckDosCapabilities / LoadDosHistory]
    SDUI[dos_ui_screen] --> UC
    OPS[dos.capabilities / start / stop / history<br/>ControlOperation] --> UC
    UC --> S[IDosService]
    S --> CAT[DosTechniqueCatalog]
    S --> SUP[DosProcessSupervisor]
    S --> R[IDosRepository]
    R --> PR[IProcessRunner]
    R --> H[IDosHistoryRepository]
    H --> HIVE[(Hive: dos_history)]
    S --> PROBE[IDosToolProbe /<br/>root / interfaces]
```

Cadena estándar del proyecto: componente → cubit → **caso de uso** → servicio →
repositorio → integración. La SDUI y la control API entran por el **mismo caso
de uso** que el cubit, nunca por el cubit ni por el servicio directo.
`DosService` + `DosProcessSupervisor` son la capa de **servicio** que consumen
los casos de uso de DoS; no son el punto de entrada de la UI ni del remoto.

## 4. Catálogo de técnicas v1

Los flags son la **base** del builder; cada implementer los valida contra
`<binario> --help` en la distro objetivo y deja el argv final en el builder.
`apt` indica el paquete Debian/Raspberry Pi OS; si no está disponible en un
target, la técnica queda deshabilitada (no se vendoriza nada en v1).

### 4.1 L4 — transporte

| id | Técnica | Binario / paquete | argv base | Requisitos |
|---|---|---|---|---|
| `syn_flood` | SYN flood | `hping3` / `hping3` | flag TCP (`-S` por defecto), `-p <port>` o `-p ++1`, `--flood` o `-i u<intervalo_us>`, extras | root |
| `udp_flood` | UDP flood | `hping3` | `--udp`, `-p <port>` o `-p ++1`, `--flood` o `-i u<intervalo_us>`, extras | root |
| `icmp_flood` | ICMP flood | `hping3` | `--icmp`, `--flood` o `-i u<intervalo_us>`, extras | root |
| `tcp_connect_flood` | Flood de conexiones TCP | `nping` / `nmap` | `--tcp-connect -p <port> --rate <pps> --count <rate×duración>`, extras nping | root (raw) |

> **Estado (2026-11-13): implementado.** Las cuatro técnicas L4 se ejecutan con
> sus builders reales. `nping` agrega `--count = rate × duración` (acotado
> 1..10.000.000) para no terminar a los 5 paquetes. Root es requisito de las
> cuatro; si falta `hping3` o `nping`, la técnica se deshabilita con el motivo.
> El provisioning de `hping3` y `nping` (paquete `nmap`) ya está cubierto; ver
> §10. La familia aplicación también está implementada (§4.2), la de recursos
> en §4.3 y la de inalámbrico en §4.4; solo amplificación (§4.5) sigue declarada
> sin backend.
>
> **Opciones L4 implementadas:** `flood`, `randSource`, `portSweep`, `tcpFlag`
> (`syn`/`ack`/`fin`/`rst`/`push`/`urg`/`xmas`/`ymas`), `dataSize`, `ttl`,
> `sourcePort`, `window`, `fragment` y `tos` para hping3; `sourceIp`,
> `sourcePort`, `ttl` y `dataLength` para nping. Conflictos: `flood` ignora
> `rate`; `portSweep` ignora el puerto fijo; `tcpFlag` reemplaza `-S`;
> `randSource` no aplica a nping. Los flags quedan en `DosRunRecord.options`.

### 4.2 L7 — aplicación

| id | Técnica | Binario / paquete | argv base | Requisitos |
|---|---|---|---|---|
| `http_flood` | HTTP flood | `siege` / `siege` | `-c <concurrencia> -t <duración>S -b <url>` | url |
| `slowloris` | Slowloris (headers lentos) | `slowhttptest` / `slowhttptest` | `-H -c <concurrencia> -r <rate> -i <intervalo> -l <duración> -u <url>` | url |
| `slow_read` | Slow read | `slowhttptest` | `-X -c <concurrencia> -r <rate> -i <intervalo> -l <duración> -u <url>` | url |
| `slow_post` | Slow body (POST lento) | `slowhttptest` | `-B -c <concurrencia> -r <rate> -i <intervalo> -l <duración> -u <url>` | url |

> **Estado (2026-11-13): implementado.** Las cuatro técnicas L7 se ejecutan con
> `siege` y `slowhttptest`. La URL se compone como
> `http(s)://<target>:<port><path>` (`tls` elige el esquema), `path` se
> restringe a `/`, `/login`, `/api`, `/search` y el puerto se elige a mano.
> Opciones: `port`, `path`, `tls`, `concurrency`, `rate` (conn/s), `interval` y
> `duration`; `slowhttptest` no usa `-p`. `siege`/`slowhttptest` se detectan en
> el probe y se provisionan en `setup_dry_devil.sh` + `Recommends`. La UI local
> sigue aceptando solo IPv4 como objetivo (sin hostname/vhost) y `tls` no
> autoconmuta el puerto.

### 4.3 Recursos

| id | Técnica | Binario / paquete | argv base | Requisitos |
|---|---|---|---|---|
| `dhcp_starvation` | DHCP starvation | `yersinia` / `yersinia` (fallback opcional `dhcpig`) | `yersinia dhcp -attack 1 -interface <iface>` | root + iface |
| `arp_flood` | ARP flood | `arping` / `iputils-arping` | `-U -q -c <n> -i <intervalo> -I <iface> <host>` | root + iface |
| `mac_flood` | MAC/CAM table flood | `macof` / `dsniff` | `-i <iface> -n <n>` | root + iface |
| `tcp_exhaustion` | Agotamiento de conexiones | `nping` / `nmap` | `--tcp-connect -p <port> --rate <pps> -c <n> <host>` | root |

> **Estado (2026-11-13): implementado.** Las cuatro técnicas de recursos se
> ejecutan con `ResourceExhaustionArgvBuilder`: `yersinia dhcp -attack 1`,
> `arping -U -q -c <count> -i <interval> -I <iface> <host>`,
> `macof -i <iface> -n <count>` y `nping --tcp-connect`. Opciones: `interface`
> (DHCP/ARP/MAC), `count`, `interval` (ARP) y `port`/`rate`
> (`tcp_exhaustion`). `duration` no se emite: la corta el supervisor.
> `yersinia`, `arping` (`iputils-arping`) y `macof` (`dsniff`) se detectan en el
> probe y se provisionan como **opcionales**; si faltan, la técnica se
> deshabilita y la app arranca igual. La deuda de hostname/vhost y TLS→443 es de
> L7 y no cambia con esta familia.

### 4.4 Inalámbrico (v1 implementado)

| id | Técnica | Binario / paquete | argv base | Requisitos |
|---|---|---|---|---|
| `deauth_flood` | Deauth/disassoc flood | `aireplay-ng` / `aircrack-ng` | `--deauth 0 -a <bssid> [-c <cliente>] <iface_monitor>` | root + binario + interfaz WiFi (+ BSSID) |
| `auth_flood` | Auth flood | `mdk4` / `mdk4` | `<iface_monitor> a [-a <bssid>]` | root + binario + interfaz WiFi |
| `beacon_flood` | Beacon flood | `mdk4` / `mdk4` | `<iface_monitor> b` | root + binario + interfaz WiFi |

> **Estado (2026-11-16): implementado.** `WirelessArgvBuilder` construye los tres
> argv con la interfaz **ya en modo monitor**. `DosService` valida la interfaz
> contra `wirelessInterfaceOptions` (WiFi gestionada o ya en monitor), pide el
> lease a `IMonitorModeManager.enable` —que ejecuta `nmcli disconnect`,
> `systemctl stop NetworkManager/wpa_supplicant`, `airmon-ng check kill` y
> `airmon-ng start <base>`—, sustituye `interface` por la interfaz monitor en el
> config efectivo y recién entonces delega en el supervisor. BSSID y cliente son
> MAC `aa:bb:cc:dd:ee:ff`; `DosArgvSupport.isUsableMac` rechaza
> `00:00:00:00:00:00`. `deauth_flood` exige BSSID; `auth_flood` lo acepta
> opcional; `beacon_flood` no lo usa. `duration` no se emite al binario: la corta
> el supervisor.
>
> **Restauración:** al terminar por stop, duración, salida, fallo de arranque o
> dispose, `DosService._restoreMonitor()` devuelve la interfaz a `managed`,
> levanta la interfaz y reinicia NetworkManager/wpa_supplicant/avahi + `nmcli`.
> Un monitor que DoS no creó (`owned=false`) no se restaura. El lease se
> persiste en runtime (`DRY_DEVIL_MONITOR_LEASE`/`DRY_DEVIL_RUNTIME_DIR` →
> `/run/dry-devil` → XDG/temp), incluye `ownerPid` y `recoverStaleLease` lo
> reintenta tras un crash. La recuperación omite leases cuyo `ownerPid` sigue
> vivo en otro proceso (guarda `monitor_mode_lease_foreign_owner`); un
> `ownerPid` ausente o muerto se trata como huérfano. Corre en el bootstrap de la
> app kiosco (`app_bootstrap.dart`, sin bloquear), en el arranque del daemon
> (`remote_ui_composition.dart`) y antes de cada corrida inalámbrica.
> No se ejecuta `airmon-ng` desde Handshake para esta feature ni se captura.

### 4.5 Amplificación / reflection (avanzada, alto riesgo)

| id | Técnica | Binario / paquete | argv base | Requisitos |
|---|---|---|---|---|
| `dns_amplification` | DNS amplification | `hping3` | `--udp -a <fuente_spoofeada> -p 53 --data <hex> <resolver>` | root + spoofing |
| `ntp_amplification` | NTP monlist | `hping3` | `--udp -a <fuente_spoofeada> -p 123 --data <hex> <resolver>` | root + spoofing |
| `memcached_amplification` | Memcached amplification | `hping3` | `--udp -a <fuente_spoofeada> -p 11211 --data <hex> <resolver>` | root + spoofing |

- Se marcan `DosRisk.high` y la confirmación exige un segundo toggle
  “entiendo el riesgo de spoofing”.
- El payload hex se valida (hex par, longitud máxima) y **no** se guarda en
  historial (solo se registra su longitud).
- El objetivo es el **resolver/amplificador**, y la fuente spoofeada es la
  víctima; la UI lo explica para evitar configuraciones invertidas.

## 5. Modelo de datos (Hive)

Caja: `dos_history` (se abre en el repositorio, nunca en la UI). Retención: 50
registros, los más recientes primero.

```mermaid
erDiagram
    DOS_RUN_RECORD {
        string id
        datetime startedAt
        datetime finishedAt
        string techniqueId
        string family
        string target
        int port
        int durationSeconds
        int rate
        int concurrency
        string interfaceName
        string bssid
        string spoofSource
        int payloadBytes
        int exitCode
        string outcome
        string errorCode
    }
```

No se persisten: payloads completos, credenciales, claves ni rutas locales.
`outcome` ∈ `completed | failed | cancelled | interrupted`.

## 6. Contratos

### 6.1 Entidades (`lib/modules/dos/entities/`)

- `dos_family.dart` — `enum DosFamily { transport, application, resource, wireless, amplification }`.
- `dos_risk.dart` — `enum DosRisk { low, medium, high }`.
- `dos_requirement.dart` — `enum DosRequirement { root, interface, monitorMode, spoofing, url, bssid }`.
- `dos_param_spec.dart` — nombre, label, tipo (`ip`, `port`, `int`, `bool`, `enum`, `string`, `interface`, `mac`, `url`, `hex`), requerido, default, min/max, choices, ayuda.
- `dos_technique_spec.dart` — `id`, `family`, `label`, `summary`, `binary`, `aptPackage`, `toolId`, `risk`, `requirements`, `params`, `defaults`, `riskNote`.
- `dos_target.dart` — host/URL normalizados.
- `dos_run_config.dart` — técnica + objetivo + parámetros resueltos (inmutable, `Equatable`).
- `dos_capabilities.dart` — `isRoot`, `tools: Map<DosToolId, DosToolStatus>`, `interfaces`, `monitorInterfaces`, `activeSessionId`.
- `dos_session.dart` — `id`, `techniqueId`, `config`, `startedAt`, `pid`, `stdoutLines`, `stderrLines`, `exitCode`, `stop()`.
- `dos_run_record.dart` — registro de historial.

### 6.2 Servicios (`lib/modules/dos/services/`)

- `i_dos_service.dart`:
  - `CheckDosCapabilitiesOutput checkCapabilities(CheckDosCapabilitiesInput)`
  - `StartDosAttackOutput start(StartDosAttackInput)`
  - `StopDosAttackOutput stop(StopDosAttackInput)`
- `input_output/check_dos_capabilities/`, `input_output/start_dos_attack/`, `input_output/stop_dos_attack/` con `XxxSuccess` / `XxxFailed(AppError)`.
- `dos_service.dart` — orquesta catálogo, preflight (root/binario/interfaz/argv), supervisor y registro.
- `catalog/dos_technique_catalog.dart` — registro de specs + lookup por id/familia.
- `command_builder/` — un builder por familia, todos implementan `IDosArgvBuilder`:
  - `transport_flood_argv_builder.dart`
  - `application_flood_argv_builder.dart`
  - `resource_exhaustion_argv_builder.dart`
  - `wireless_argv_builder.dart`
  - `amplification_argv_builder.dart`
- `supervisor/dos_process_supervisor.dart` — lanza con `IDetachedProcessRunner.startDetached` cuando está disponible (`setsid`, PGID = PID; fallback `IProcessRunner.start`), impone corte por duración (opcional, configurable), recoge salida y al detener envía SIGINT al grupo de procesos (`Process.killPid(-pid)`), espera 3 s y fuerza SIGKILL + 1 s; las señales directas son el fallback. Así no quedan workers de `siege`/`slowhttptest` huérfanos.
- `dos_history_service.dart` — guarda/consulta registros.
- `dos_preflight_validator.dart` — valida tipos/rangos/allowlist de argv y requisitos de capacidad.

### 6.3 Repositorios (`lib/modules/dos/repositories/`)

- `i_dos_repository.dart` / `dos_repository.dart`:
  - `Result<DosSession> start(DosStartCommand)`
  - `Result<void> stop(StopDosCommand)`
  - `Result<DosCapabilities> probeCapabilities()`
- `query/dos_start_command.dart`, `dos_stop_command.dart`, `dos_history_query.dart`.
- `i_dos_history_repository.dart` / `dos_history_repository.dart`:
  - `Result<void> save(DosRunRecord)`
  - `Result<List<DosRunRecord>> findAll(DosHistoryQuery)`

### 6.4 Cubit (`components/dos_panel/cubit/`)

`DosState` inmutable + `Equatable`:

```dart
enum DosPhase {
  loadingCapabilities,
  selectingFamily,
  selectingTechnique,
  configuringTarget,
  configuringParams,
  confirming,
  running,
  finished,
  failed,
}
enum DosOutcome { none, completed, failed, cancelled, interrupted }
```

Campos: `phase`, `capabilities`, `family`, `selectedTechnique`, `paramValues`,
`logs` (máx. 2000 líneas), `elapsed`, `exitCode`, `outcome`, `error`, `history`.
`DosCubit` cancela `StreamSubscription` y timers en `stop()` y `dispose()`.

## 7. UI/UX

Ruta: `lib/modules/dos/components/dos_panel/`.

```text
dos_panel.dart
steps/
  dos_family_step.dart
  dos_technique_step.dart
  dos_target_step.dart
  dos_params_step.dart
  dos_confirm_step.dart
widgets/
  dos_execution_view.dart
  dos_console_view.dart        # 2000 líneas, auto-follow, DdScrollArea
  dos_technique_card.dart
  dos_param_field.dart         # renderiza según DosParamSpec
```

Las acciones primarias `Iniciar` y `Detener` no son widgets del cuerpo: viven en
el app bar del shell. El panel solo muestra estado, resumen, consola e historial.

Flujo:

1. **Familia** — 5 botones/tarjetas con icono y descripción; `DdScrollArea` si no
   cabe. Sin aviso de uso autorizado duplicado: vive en el README.
2. **Técnica** — lista filtrada por familia desde el catálogo; técnicas no
   disponibles aparecen deshabilitadas con motivo. El avance es un botón icónico
   (flecha/check/bloqueo) en la misma fila que «Riesgo …», sin texto redundante;
   `Semantics` conserva la etiqueta accesible. Navegación con `DdDpad` y botones
   cuando aplique.
3. **Objetivo** — host con `DdNumberSpinner` (patrón Nmap); cada octeto se
   edita tocando su valor, sin lápiz ni diálogo de dirección completa. El valor
   inicial es la IP local detectada y no se pisa si el operador la edita. Para L7
   la URL se compone internamente con IP + puerto + ruta + TLS; BSSID/cliente con
   campos hex guiados; selección de interfaz desde las detectadas.
4. **Parámetros** — se generan desde `DosParamSpec`: `DdNumberStepper` para
   enteros/rate/duración con edición manual opcional, `DdSwitch` para bool,
   botones cíclicos para enums, `DdNumberSpinner` para IP/puerto. Defaults
   conservadores (duración 30 s, rate 100 pps, concurrencia 10). Los flags L4 y
   las opciones L7 avanzadas viven en **Opciones avanzadas**.
5. **Confirmación** — resumen de técnica, objetivo, puerto, ruta, TLS, intervalo,
   duración, tasa, flags activos e interfaz + nivel de riesgo. La acción `Iniciar`
   en el app bar del shell es la confirmación explícita. No hay switch de
   autorización/riesgo; la autorización se declara en el README raíz.
6. **Ejecución** — consola viva, elapsed, PID, estado y `DdProgress` cuando
   aplique. La acción `Detener` vive en el app bar, no en el cuerpo. Al
   terminar: resultado, motivo y acceso al historial.

Reglas de UI: solo widgets `Dd*`, scroll siempre `DdScrollArea`, targets táctiles
≥ 48 lpx (excepciones justificadas 36–40 px solo para steppers), `buildWhen`
para limitar rebuilds y liberación de controllers/cubit al salir. **«Atrás» y
«Siguiente» viven en el app bar del shell (chevrons izquierdo/derecho), nunca en
el footer**; en DoS las acciones primarias `Iniciar` y `Detener` también
viven en el app bar y no se duplican en el footer ni en el cuerpo. El footer no
lleva «Continuar» ni acciones primarias de DoS. Esta regla es global (AGENTS.md
y skill `design-system`) y no se duplica en el cuerpo del panel.

## 8. SDUI y control API

### 8.1 Operaciones (`lib/modules/control_api/services/operations/dos/`)

| Acción | Argumentos | Salida |
|---|---|---|
| `dos.capabilities` | — | root, herramientas/versiones, interfaces, monitor, `wirelessInterfaces`, `monitorableInterfaces`, `wirelessInterfaceOptions`, `iwAvailable`, `wirelessUnavailableReason`, sesión activa y catálogo con disponibilidad/parámetros |
| `dos.start` | `technique` obligatorio y `target` obligatorio según la técnica (inalámbrico no lo usa); `port`, `rate`, `duration`, `dataSize`, `ttl`, `sourcePort`, `window`, `tos`, `dataLength`, `count`, `interval` (int); `flood`, `randSource`, `portSweep`, `fragment` (bool); `tcpFlag` (enum); `sourceIp`, `interface` (string); `bssid`, `client` (`ControlArgumentType.mac`, MAC `aa:bb:cc:dd:ee:ff`; todo ceros rechazada; `client` vacío = todos); `confirmed` (bool, **obligatorio true**) | `sessionId`, `pid`, `startedAt`, `techniqueId`, `target` |
| `dos.stop` | — (detiene la sesión activa) | `outcome`, `exitCode` |
| `dos.history` | `limit` (int, default 20) | registros sin payload, con `options` |

- `dos.start` resuelve los defaults del catálogo para los argumentos omitidos y aplica las mismas validaciones que el builder local.
- `dos.capabilities` lista todas las familias y técnicas del catálogo; las de
  transporte (L4), aplicación (L7), recursos e inalámbrico aparecen disponibles
  (o deshabilitadas por root/binario/`iw`/interfaz WiFi) y solo amplificación
  queda como `Backend pendiente para esta familia.` con su motivo.
- `dos.start` acepta `interface` de `wirelessInterfaceOptions` para inalámbrico;
  el servicio activa o reutiliza el monitor y el argv usa esa interfaz.
- `cancel()` delega en `IDosService.stop`; el cierre de sesión remota también detiene el proceso.
- Registrar el label `'dos' → 'DoS'` en `OperationRegistry._moduleLabels`.

### 8.2 Pantalla SDUI

`lib/modules/remote_ui/screens/dos_ui_screen.dart`:

- Cabecera + capacidades (root, binarios faltantes, interfaz monitor,
  `wirelessUnavailableReason`).
- Selector de técnica de todas las familias con backend (L4, L7, recursos e
  inalámbrico) desde el catálogo; amplificación se muestra como no disponible
  con el motivo de `dos.capabilities`.
- Formulario de objetivo/parámetros con los mismos tipos del esquema. El campo
  MAC de BSSID/cliente viaja como `kind:'text'` con metadata `format:'mac'`
  (compatibilidad hacia atrás); el servidor valida la MAC en `change`.
- Acción Iniciar (con confirmación) y acción Detener en el app bar, y consola
  con streaming.
- Historial reciente.

Registrar en `UiScreenRegistry` en `ioc_manager.dart` y en
`remote_ui_composition.dart`.

## 9. Seguridad, autorización y limpieza

- **Confirmación explícita** obligatoria en UI, SDUI y control API
  (`confirmed=true`). No hay aceptación de riesgo separada ni
  `highRiskAcknowledged`; la acción `Iniciar` en el app bar es la confirmación.
- **Autorización** en el README raíz; no se pide un checkbox ni un switch en la
  UI. La advertencia legal no se duplica en cada pantalla.
- **`Detener` siempre disponible** en el app bar durante la ejecución; también
  `cancel` remoto y parada al cerrar la app o cambiar de feature.
- **Una sesión activa**: un segundo `start` devuelve `CouldNotExecute` con
  “ya hay una prueba DoS en curso”.
- **Cleanup**: `interrupt()` envía SIGINT, se esperan 3 s y `forceKill()` envía
  SIGKILL, con 1 s más de gracia. `DosRepository` arranca con
  `IDetachedProcessRunner.startDetached` (`setsid`, sin `-w`) y las señales van
  al PGID (`Process.killPid(-pid, signal)`), de modo que los workers de
  `siege`/`slowhttptest` y los procesos de recursos no sobreviven; con un runner
  sin esa capacidad se usan señales directas. Se registra el resultado aunque
  falle el arranque.
- **Sin topes duros** por decisión del operador. Los defaults son conservadores
  y la UI muestra una recomendación de duración/rate; el operador puede
  subirlos.
- **Auditoría**: historial Hive + log de aplicación con inicio/fin, técnica,
  objetivo, duración, código de salida y outcome (sin payload).
- **Root**: la app/daemon ya corren como root (ADR 0003). Si no hay root, las
  técnicas que lo requieren se deshabilitan con motivo.
- **Monitor mode:** DoS no captura ni escanea y no cambia canal. Para
  inalámbrico activa el monitor bajo un **lease** (`IMonitorModeManager`) y lo
  restaura al terminar; un monitor que no creó no se toca. El lease guarda
  `ownerPid` y `recoverStaleLease` corre en el bootstrap de la app kiosco, en el
  daemon headless y antes de cada corrida, omitiendo un lease con owner vivo. Si
  Handshake está capturando, se advierte la colisión y se permite continuar solo
  tras confirmación (no se bloquea por decisión de salvaguardas mínimas).

## 10. Capacidades y provisioning

- **Implementado (2026-11-16):** `SoftwareToolId` incluye `hping3`, `nping`,
  `slowhttptest` y `siege` como herramientas **no opcionales**; `nping` se
  provisiona con el paquete `nmap`. Las de recursos (`yersinia`, `arping` con
  paquete `iputils-arping` y `macof` con paquete `dsniff`) son **opcionales**.
  Las de inalámbrico, `mdk4` y `aireplayNg` (paquete `aircrack-ng`), están en
  `Depends` del `.deb` y se instalan desde `setup_dry_devil.sh`; `iw` sigue como
  dependencia/recomendación existente (`Recommends`) y se usa para detectar y
  conmutar la interfaz. El módulo DoS degrada y deshabilita sus técnicas si
  falta una herramienta opcional, pero la app arranca. La pantalla Software ya
  las muestra, detecta e instala; un binario ausente deshabilita sus técnicas
  con el motivo (`AppError.NotFound`).
- **Pendiente:** amplificación reutiliza `hping3`, ya provisionado; su backend
  de ejecución y su ayuda avanzada siguen fuera de esta fase.
- `IDosToolProbe` (o reutilizar `IVulnToolProbe`) con `which` + versión
  (`--version`/`-h` con timeout corto) y caché por sesión.
- `softwarereport`/pantalla Software: reporta las herramientas faltantes y el
  motivo de las técnicas deshabilitadas.
- No se vendorizan binarios ni se descargan desde Internet en runtime. Si un
  paquete no existe en la distro, el script de instalación reporta y continúa.

## 11. Registro e integración

| Punto | Cambio |
|---|---|
| `lib/infrastructure/ioc_manager.dart` | `IDosRepository`, `IDosHistoryRepository`, `IDosService`, `DosTechniqueCatalog` (singleton), `DosCubit` (factory), pantalla en `UiScreenRegistry`, operaciones en `OperationRegistry`. |
| `lib/infrastructure/remote_ui_composition.dart` | Las mismas dependencias para el daemon headless (sin Flutter). |
| `lib/modules/shell/entities/feature_option.dart` | `dos('DoS', Icons.speed)` o icono equivalente. |
| `lib/modules/shell/components/app_shell/app_shell.dart` | `_contentFor` → `DosPanel`; creación/cierre de cubit y parada de sesión al cambiar de feature. |
| `lib/modules/control_api/services/operations/operation_registry.dart` | Label `dos` y alta de las 4 operaciones. |
| `docs/features/README.md` | Índice de la feature. |

## 12. Pasos de implementación

Cada paso lo ejecuta **un** `implementer` y termina con `flutter analyze`
limpio para los archivos tocados.

| Paso | Alcance | Estado |
|---|---|---|
| 0 | Documentación de la feature | Hecho |
| 1 | Entidades y catálogo | Hecho |
| 2 | Capacidades, probe y provisioning | Hecho |
| 3 | Builders L4 + L7 | Hecho |
| 4 | Builders recursos + inalámbrico | Hecho |
| 4b | Inalámbrico v1 (monitor + lease + restore) | Hecho (v1) |
| 5 | Builders amplificación | Pendiente (fuera de v1) |
| 6 | Repositorio, supervisor e historial | Hecho |
| 7 | Servicio y preflight | Hecho |
| 8 | Cubit | Hecho |
| 9 | UI local | Hecho |
| 10 | DI, shell y ruta | Hecho |
| 11 | SDUI y control API | Hecho |
| 12 | Revisión headless + SDUI | Hecho |
| 13 | Tests y gate | Opcional, no ejecutado |

**v1 incluye** L4, L7, recursos e inalámbrico (`deauth_flood`, `auth_flood`,
`beacon_flood`). Amplificación queda declarada y deshabilitada; no forma parte
de v1.

### Paso 0 — Documentación

- Crear `docs/features/dos/flow.md` (Mermaid: UI/SDUI/API → servicio → repo →
  proceso; estados del cubit; tabla de errores), `data-model.md` (Hive
  `dos_history`) y `README.md` de la feature.
- **Aceptación:** diagramas renderizan, errores y retención documentados,
  índice actualizado.

### Paso 1 — Entidades y catálogo vacío

- Crear `lib/modules/dos/entities/*` y `services/catalog/dos_technique_catalog.dart`
  con las familias y el registro (sin builders todavía).
- **Aceptación:** entidades inmutables/`Equatable`, catálogo consultable por
  id/familia, `flutter analyze` limpio.

### Paso 2 — Capacidades y provisioning

- `DosToolId`/`DosToolStatus`, probe con `which`+versión, detección de root,
  interfaces y monitor mode.
- Ampliar `SoftwareToolId`, `setup_dry_devil.sh` y `packaging/DEBIAN/control`.
- **Aceptación:** en el portátil se listan herramientas presentes/ausentes y la
  UI puede deshabilitar técnicas; sin binarios no hay crash.

### Paso 3 — Builders L4 + L7

- `transport_flood_argv_builder.dart`, `application_flood_argv_builder.dart`,
  specs de `syn_flood`, `udp_flood`, `icmp_flood`, `tcp_connect_flood`,
  `http_flood`, `slowloris`, `slow_read`, `slow_post`.
- **Aceptación:** tests manuales de argv (unit opcional si se piden) y
  validación de tipos/rangos; sin shell, sin strings concatenados.

### Paso 4 — Builders recursos + inalámbrico (hecho)

- `resource_exhaustion_argv_builder.dart`, `wireless_argv_builder.dart` y sus
  specs.
- **Aceptación:** requiere iface/monitor/BSSID validados; técnicas
  deshabilitadas si falta capacidad.

### Paso 4b — Inalámbrico v1: monitor, lease y restauración (hecho)

- `IMonitorModeManager`/`MonitorModeManager`, `EnableMonitorModeQuery`,
  `RestoreMonitorModeQuery`, `MonitorModeLease` y
  `RuntimeMonitorModeLeaseStore`; `DosService` pide `enable`, usa
  `monitorInterface` en el config efectivo y restaura en `onFinished`/abortos.
- Probe de `mdk4`/`aireplay-ng` y de `iw dev`; `DosCapabilities` ampliado con
  `wirelessInterfaces`, `monitorableInterfaces`, `wirelessInterfaceOptions`,
  `monitorInterfaces`, `iwAvailable` y `wirelessUnavailableReason`.
- **Aceptación:** `deauth_flood`/`auth_flood`/`beacon_flood` construyen el argv
  con la interfaz monitor; la interfaz vuelve a `managed` al terminar; un
  monitor existente no se restaura; el lease sobrevive a un crash y
  `recoverStaleLease` lo reintenta (bootstrap de la app, arranque del daemon y
  antes de cada corrida), omitiéndolo si `ownerPid` sigue vivo en otro proceso.

### Paso 5 — Builders amplificación

- `amplification_argv_builder.dart`, specs DNS/NTP/memcached, validación de
  hex, spoofing y confirmación explícita con aviso de alto riesgo.
- **Aceptación:** payload inválido rechazado; argv sin payload en logs.

### Paso 6 — Repositorio, supervisor e historial

- `dos_repository.dart` sobre `IProcessRunner`/`IDetachedProcessRunner`,
  `DosProcessSupervisor` (corte por duración, SIGINT → 3 s → SIGKILL → 1 s al
  PGID), `dos_history_repository.dart` + caja Hive.
- **Aceptación:** `start/stop` real con un proceso de prueba (`sleep` o
  `hping3` a localhost), sin huérfanos, historial persistido y acotado a 50.

### Paso 7 — Servicio y preflight

- `IDosService`/`DosService` con `checkCapabilities/start/stop`, outputs
  sealed, preflight de root/binario/iface/monitor/argv y sesión única.
- **Aceptación:** cada fallo mapea a un `AppError` tipado; segundo `start`
  rechazado; parada idempotente.

### Paso 8 — Cubit

- `DosCubit` + `DosState`, fases del wizard, suscripciones a stdout/stderr,
  elapsed, watchdog, cancelación y `dispose`.
- **Aceptación:** transiciones completas y cancelación sin fugas; estado
  limitado a 2000 líneas.

### Paso 9 — UI local

- `DosPanel` y pasos/widgets descritos en §7.
- **Aceptación:** flujo completo en ventana 480x320 simulado
  (`DRY_DEVIL_WINDOW_WIDTH/HEIGHT`), todo con `Dd*`, scroll con controles,
  `Iniciar`/`Detener` usables con touch desde el app bar, sin overflow.

### Paso 10 — DI, shell y ruta

- Registrar en `ioc_manager.dart`, añadir `FeatureOption.dos`, enrutar en
  `app_shell.dart`, parar sesión al cambiar de feature/salir.
- **Aceptación:** el módulo abre desde el shell, el cubit se crea/cierra una vez
  y no quedan procesos al volver.

### Paso 11 — SDUI y control API (implementado)

- `dos_ui_screen.dart`, operaciones `dos.capabilities/start/stop/history`,
  label del módulo, registro en ambos roots.
- **Aceptación:** `dos.capabilities` responde en el daemon; `dos.start` con
  `confirmed=true` inicia y `dos.stop` corta; la pantalla SDUI replica el flujo;
  GUI y headless comparten servicio.

### Paso 12 — Revisión obligatoria

- Ejecutar checklist de `.opencode/agents/headless-reviewer.md` y
  `.opencode/agents/sdui-reviewer.md`; corregir `FAIL` con el implementer.
- **Aceptación:** ambos revisores en `PASS`.

### Paso 13 — Tests y gate (OPCIONAL, solo si el operador lo pide)

- Unit por capa, widget del panel y e2e; `./scripts/check_full.sh`.
- **Aceptación:** gate en verde.

## 13. Riesgos y mitigaciones

| Riesgo | Impacto | Mitigación |
|---|---|---|
| Spoofing/amplificación mal configurada | Muy alto (terceros) | Familia marcada `high`, confirmación explícita con aviso, texto que distingue resolver vs víctima, payload no persistido. |
| Saturación de la Pi Zero 2 W | UI congelada, SSH caído | Una sesión, defaults bajos, consola acotada, `buildWhen`, proceso separado y corte por duración sugerido. |
| `siege`/`slowhttptest`/`mdk4` crean workers | Huérfanos tras Detener | Arranque con `setsid` (PGID = PID) y señales al grupo (`killPid(-pid)`); SIGINT, 3 s y SIGKILL, 1 s más. |
| `IProcessRunner` no soporta env/timeout | Falta control | Supervisor con `Timer` y cancelación; no se modifica la interfaz salvo necesidad justificada. |
| Paquetes ausentes según distro | Técnicas inutilizables | Probe + estado deshabilitado con motivo; `Recommends`/`Suggests` y script tolerante (solo `mdk4`/`aircrack-ng` van en `Depends`). |
| Monitor mode no disponible | Wireless no arranca | Preflight con motivo (root, `iw`, interfaz WiFi) y `wirelessUnavailableReason`; el enable falla con rollback. |
| Fallo al activar/restaurar monitor | Adaptador sin red o en monitor | `MonitorModeManager` revierte el enable, serializa operaciones, conserva el lease si el restore es parcial y `recoverStaleLease` reintenta; nunca restaura un monitor ajeno. |
| Lease con `ownerPid` vivo en otro proceso | Doble restauración o corte de una corrida ajena | `recoverStaleLease` omite el lease (`monitor_mode_lease_foreign_owner`) hasta que el dueño muera. |
| Colisión con Handshake/captura | Tráfico y radio inestables | Aviso y confirmación; una sesión DoS; DoS no captura ni cambia canal. |
| Apagado con sesión wireless activa | Proceso o monitor huérfano | `dispose()` detiene con SIGINT/SIGKILL y restaura el lease dentro del timeout de 15 s. |
| Interfaz objetivo = uplink local | Pérdida de control del equipo | Aviso en confirmación; no se bloquea (decisión del operador). |
| Root no disponible | Técnicas L4/wireless no corren | Detección y deshabilitado con `AppError` claro. |

## 14. Decisiones resueltas en este plan

1. **DHCP starvation:** `yersinia dhcp -attack 1` como primario (paquete Debian);
   `dhcpig` queda como alternativa si está instalado. No se vendoriza.
2. **Monitor mode:** DoS lo activa y lo restaura bajo un lease
   (`IMonitorModeManager`); Handshake no participa en esta feature. Un monitor
   preexistente (`owned=false`) se reutiliza sin restaurarlo. DoS no captura ni
   escanea.
3. **Árbol de procesos:** `DosRepository` arranca con
   `IDetachedProcessRunner.startDetached` (`setsid`, sin `-w`, PGID = PID) y el
   supervisor envía SIGINT/SIGKILL al grupo de procesos
   (`Process.killPid(-pid, signal)`); con runners sin esa capacidad usa señales
   directas. No se usa `pkill -P` ni un shell.
4. **Amplificación:** incluida con confirmación explícita y advertencia; el objetivo
   es el amplificador y la fuente spoofeada es la víctima.

## 15. Definición de terminado (v1)

- Módulo visible en el shell y usable con touch en 480x320.
- Catálogo con las 18 técnicas y estados de disponibilidad correctos.
- v1 ejecutable: L4, L7, recursos e inalámbrico (`deauth_flood`, `auth_flood`,
  `beacon_flood`); amplificación declarada y deshabilitada.
- Confirmación, acción `Detener` en el app bar, cancelación y cleanup
  verificados.
- Inalámbrico activa y restaura el modo monitor; un monitor ajeno no se toca.
- Historial Hive con retención y sin payloads.
- Paridad SDUI y control API (catálogo + start/stop/history + `bssid`/`client`)
  en GUI y daemon.
- `flutter analyze` limpio.
- `headless-reviewer` y `sdui-reviewer` en PASS.
