# Plan: módulo DoS (pruebas de denegación de servicio autorizadas)

> Estado: **planificado, sin implementar**.
> Este documento es el plan de ejecución para el pipeline
> `explore → planner → implementer → headless-reviewer + sdui-reviewer`.
> No autoriza por sí mismo el uso contra terceros: todo ensayo debe ocurrir en
> redes propias, de un cliente que contrató la auditoría o en réplicas de
> laboratorio.

## 1. Objetivo

Añadir a Dry Devil un módulo **DoS** único y extensible que permita seleccionar
una técnica de denegación de servicio de un catálogo, configurar el objetivo y
los parámetros, ejecutarla con confirmación explícita, ver su salida en vivo y
detenerla en cualquier momento. Debe funcionar en la UI local (480x320,
touch-first), por SDUI y por la control API/daemon headless.

### Decisiones fijas del operador

| Tema | Decisión |
|---|---|
| Vectores v1 | L4 (SYN/UDP/ICMP), L7 (HTTP flood, slowloris, slow read), agotamiento (DHCP, ARP/MAC, conexiones TCP), inalámbrico (deauth/auth/beacon) y amplificación/reflection (DNS/NTP/memcached). |
| Motor | Envolver **binarios del sistema**; no se implementan floods nativos en Dart. |
| Salvaguardas | **Solo confirmación explícita.** Sin topes duros de tasa ni duración impuestos por la app. Sí: pantalla de confirmación, STOP siempre visible, cancelación real (SIGINT → SIGKILL), cleanup al salir y registro en historial. |
| Alcance remoto | **Paridad completa desde el inicio**: `FeatureOption`, `app_shell`, `UiScreenRegistry`, `OperationRegistry` y ambos composition roots. |
| Tests | No se escriben salvo pedido explícito; queda un paso final opcional de gate. |

### No objetivos

- No se implementan exploits ni bypass de autorización.
- No se automatiza el descubrimiento de amplificadores abiertos en Internet.
- No se activa monitor mode desde este módulo (lo posee Handshake); DoS lo
  **exige ya activo** y lo detecta.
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
   app y cancelación remota; SIGINT y, a los 5 s, SIGKILL (árbol de procesos
   incluido).

## 3. Arquitectura

```mermaid
flowchart TD
    UI[DosPanel<br/>wizard touch] --> C[DosCubit]
    SDUI[dos_ui_screen] --> C
    OPS[dos.start / dos.stop<br/>ControlOperation] --> S
    C --> S[IDosService]
    S --> CAT[DosTechniqueCatalog]
    S --> SUP[DosProcessSupervisor]
    S --> R[IDosRepository]
    R --> PR[IProcessRunner]
    R --> H[IDosHistoryRepository]
    H --> HIVE[(Hive: dos_history)]
    S --> PROBE[IDosToolProbe /<br/>root / interfaces]
```

Cadena estándar del proyecto: componente → cubit → servicio →
repositorio → integración. La SDUI y la control API entran por el servicio, no
por el cubit.

## 4. Catálogo de técnicas v1

Los flags son la **base** del builder; cada implementer los valida contra
`<binario> --help` en la distro objetivo y deja el argv final en el builder.
`apt` indica el paquete Debian/Raspberry Pi OS; si no está disponible en un
target, la técnica queda deshabilitada (no se vendoriza nada en v1).

### 4.1 L4 — transporte

| id | Técnica | Binario / paquete | argv base | Requisitos |
|---|---|---|---|---|
| `syn_flood` | SYN flood | `hping3` / `hping3` | `-S --flood -p <port> <host>`; con tasa: `-i u<intervalo_us>` en lugar de `--flood` | root |
| `udp_flood` | UDP flood | `hping3` | `--udp --flood -p <port> <host>` | root |
| `icmp_flood` | ICMP flood | `hping3` | `--icmp --flood <host>` | root |
| `tcp_connect_flood` | Flood de conexiones TCP | `nping` / `nmap` | `--tcp-connect -p <port> --rate <pps> <host>` | root (raw) |

### 4.2 L7 — aplicación

| id | Técnica | Binario / paquete | argv base | Requisitos |
|---|---|---|---|---|
| `http_flood` | HTTP flood | `siege` / `siege` | `-c <concurrencia> -t <duración>S -b <url>` | url |
| `slowloris` | Slowloris (headers lentos) | `slowhttptest` / `slowhttptest` | `-H -c <conexiones> -r <rate> -i <intervalo> -u <url> -p <puerto>` | url |
| `slow_read` | Slow read | `slowhttptest` | `-X -c <conexiones> -r <rate> -i <intervalo> -u <url> -p <puerto>` | url |
| `slow_post` | Slow body (POST lento) | `slowhttptest` | `-B -c <conexiones> -r <rate> -i <intervalo> -u <url> -p <puerto>` | url |

> La duración/`timeout` exactos de `slowhttptest` se confirman en el builder
> (paso 5) con `slowhttptest -h`; el supervisor impone el corte por tiempo.

### 4.3 Recursos

| id | Técnica | Binario / paquete | argv base | Requisitos |
|---|---|---|---|---|
| `dhcp_starvation` | DHCP starvation | `yersinia` / `yersinia` (fallback opcional `dhcpig`) | `yersinia dhcp -attack 1 -interface <iface>` | root + iface |
| `arp_flood` | ARP flood | `arping` / `iputils-arping` | `-U -q -c <n> -i <intervalo> -I <iface> <host>` | root + iface |
| `mac_flood` | MAC/CAM table flood | `macof` / `dsniff` | `-i <iface> -n <n>` | root + iface |
| `tcp_exhaustion` | Agotamiento de conexiones | `nping` / `nmap` | `--tcp-connect -p <port> --rate <pps> -c <n> <host>` | root |

### 4.4 Inalámbrico (requiere monitor mode ya activo)

| id | Técnica | Binario / paquete | argv base | Requisitos |
|---|---|---|---|---|
| `deauth_flood` | Deauth/disassoc flood | `aireplay-ng` / `aircrack-ng` | `--deauth 0 -a <bssid> [-c <cliente>] <iface>` | root + monitor |
| `auth_flood` | Auth flood | `mdk4` / `mdk4` | `<iface> a [-a <bssid>]` | root + monitor |
| `beacon_flood` | Beacon flood | `mdk4` / `mdk4` | `<iface> b [-f <lista_ssid>]` | root + monitor |

Detección de monitor mode: `iw dev <iface> info` → `type monitor`; se reutiliza
la lógica de Handshake. Si no hay ninguna interfaz en monitor, el paso de
técnica muestra instructivo y bloquea el inicio; no se ejecuta `airmon-ng`.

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
- `supervisor/dos_process_supervisor.dart` — lanza con `IProcessRunner.start`, impone corte por duración (opcional, configurable), recoge salida, y al detener: SIGINT → espera 5 s → SIGKILL + limpieza de descendientes (`pkill -TERM -P`, luego `pkill -KILL -P`).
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
  dos_stop_button.dart         # STOP grande, siempre visible en running
```

Flujo:

1. **Familia** — 5 botones/tarjetas con icono y descripción; `DdScrollArea` si no
   cabe. Sin aviso de uso autorizado duplicado: vive en el README.
2. **Técnica** — lista filtrada por familia desde el catálogo; técnicas no
   disponibles aparecen deshabilitadas con motivo. El avance es un botón icónico
   (flecha/check/bloqueo) en la misma fila que «Riesgo …», sin texto redundante;
   `Semantics` conserva la etiqueta accesible. Navegación con `DdDpad` y botones
   cuando aplique.
3. **Objetivo** — host con `DdNumberSpinner` (patrón Nmap) o URL con
   `DdTextField` y presets `http://host:puerto/path`; BSSID/cliente con campos
   hex guiados; selección de interfaz desde las detectadas.
4. **Parámetros** — se generan desde `DosParamSpec`: `DdNumberStepper` para
   enteros/rate/duración, `DdSwitch` para bool, botones cíclicos para enums,
   `DdNumberSpinner` para IP/puerto. Defaults conservadores (duración 30 s,
   rate 100 pps, concurrencia 10).
5. **Confirmación** — resumen de técnica, objetivo, puerto, duración, tasa e
   interfaz + nivel de riesgo; toggle extra para amplificación. Botón
   `Iniciar prueba`. La advertencia de uso autorizado no se duplica en la UI.
6. **Ejecución** — consola viva, elapsed, PID, estado, `DdProgress` cuando
   aplique y **STOP grande**. Al terminar: resultado, motivo y acceso al
   historial.

Reglas de UI: solo widgets `Dd*`, scroll siempre `DdScrollArea`, targets táctiles
≥ 48 lpx (excepciones justificadas 36–40 px solo para steppers), `buildWhen`
para limitar rebuilds y liberación de controllers/cubit al salir. **«Atrás»
vive en el app bar del shell (chevron izquierdo), nunca en el footer**; el
footer solo lleva «Continuar» o el STOP. Esta regla es global (AGENTS.md y skill
`design-system`) y no se duplica en el cuerpo del panel.

## 8. SDUI y control API

### 8.1 Operaciones (`lib/modules/control_api/services/operations/dos/`)

| Acción | Argumentos | Salida |
|---|---|---|
| `dos.capabilities` | — | root, herramientas/versiones, interfaces, monitor, sesión activa |
| `dos.start` | `family` (enum), `technique` (enum), `target` (string), `port` (int), `duration` (int), `rate` (int), `concurrency` (int), `interface` (string), `bssid` (string), `client` (string), `spoofSource` (string), `url` (string), `payloadHex` (string), `confirmed` (bool, **obligatorio true**) | `sessionId`, `pid`, `startedAt`, `argvPreview` (sin payload) |
| `dos.stop` | — (detiene la sesión activa) | `stopped`, `exitCode`, `outcome` |
| `dos.history` | `limit` (int, default 20) | lista de registros sin payload |

- `execute(ctx)` valida argv con allowlist, emite `emitOutput('stdout'|'stderr', línea)` y `emitProgress(percent, mensaje)`.
- `cancel()` delega en `IDosService.stop`; el cierre de sesión remota también detiene el proceso.
- Registrar el label `'dos' → 'DoS'` en `OperationRegistry._moduleLabels`.

### 8.2 Pantalla SDUI

`lib/modules/remote_ui/screens/dos_ui_screen.dart`:

- Cabecera + capacidades (root, binarios faltantes, interfaz monitor).
- Selector de familia y técnica desde el catálogo (lista paginada).
- Formulario de objetivo/parámetros con los mismos tipos del esquema.
- Botón Iniciar (con confirmación), STOP y consola con streaming.
- Historial reciente.

Registrar en `UiScreenRegistry` en `ioc_manager.dart` y en
`remote_ui_composition.dart`.

## 9. Seguridad, autorización y limpieza

- **Confirmación explícita** obligatoria en UI, SDUI y control API
  (`confirmed=true`); sin ella, `AppError.invalidOperation`.
- **Aviso de uso autorizado** en el README y en la ayuda de la operación
  remota; no se duplica en cada pantalla de la UI.
- **STOP siempre disponible** durante la ejecución; también `cancel` remoto y
  parada al cerrar la app o cambiar de feature.
- **Una sesión activa**: un segundo `start` devuelve `CouldNotExecute` con
  “ya hay una prueba DoS en curso”.
- **Cleanup**: SIGINT → 5 s → SIGKILL; limpieza de hijos; se registra el
  resultado aunque falle el arranque.
- **Sin topes duros** por decisión del operador. Los defaults son conservadores
  y la UI muestra una recomendación de duración/rate; el operador puede
  subirlos.
- **Auditoría**: historial Hive + log de aplicación con inicio/fin, técnica,
  objetivo, duración, exit code y outcome (sin payload).
- **Root**: la app/daemon ya corren como root (ADR 0003). Si no hay root, las
  técnicas que lo requieren se deshabilitan con motivo.
- **Monitor mode**: no se activa desde DoS; se detecta y se exige. Si Handshake
  está capturando, se advierte la colisión y se permite continuar solo tras
  confirmación (no se bloquea por decisión de salvaguardas mínimas).

## 10. Capacidades y provisioning

- Ampliar `SoftwareToolId` con: `hping3`, `nping`, `slowhttptest`, `siege`,
  `yersinia`, `arping`, `macof`, `mdk4`, `aireplayNg` (opcionales).
- `IDosToolProbe` (o reutilizar `IVulnToolProbe`) con `which` + versión
  (`--version`/`-h` con timeout corto) y caché por sesión.
- `softwarereport`/pantalla Software: mostrar estas herramientas como
  opcionales, con el motivo de las técnicas deshabilitadas.
- `scripts/raspberry-pi/setup_dry_devil.sh`: agregar
  `hping3 slowhttptest siege yersinia arping dsniff mdk4` (nping viene con
  `nmap`; aireplay-ng con `aircrack-ng`). Si un paquete no existe en la distro,
  el script no debe abortar: reporta y continúa.
- `packaging/DEBIAN/control`: sumar a `Recommends`, **no** a `Depends`.
- No se vendorizan binarios ni se descargan desde Internet en runtime.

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

### Paso 4 — Builders recursos + inalámbrico

- `resource_exhaustion_argv_builder.dart`, `wireless_argv_builder.dart` y sus
  specs.
- **Aceptación:** requiere iface/monitor/BSSID validados; técnicas
  deshabilitadas si falta capacidad.

### Paso 5 — Builders amplificación

- `amplification_argv_builder.dart`, specs DNS/NTP/memcached, validación de
  hex, spoofing y doble confirmación.
- **Aceptación:** payload inválido rechazado; argv sin payload en logs.

### Paso 6 — Repositorio, supervisor e historial

- `dos_repository.dart` sobre `IProcessRunner`, `DosProcessSupervisor` (corte
  por duración, SIGINT→SIGKILL, hijos), `dos_history_repository.dart` + caja
  Hive.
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
  STOP usable con touch, sin overflow.

### Paso 10 — DI, shell y ruta

- Registrar en `ioc_manager.dart`, añadir `FeatureOption.dos`, enrutar en
  `app_shell.dart`, parar sesión al cambiar de feature/salir.
- **Aceptación:** el módulo abre desde el shell, el cubit se crea/cierra una vez
  y no quedan procesos al volver.

### Paso 11 — SDUI y control API

- `dos_ui_screen.dart`, operaciones `dos.capabilities/start/stop/history`,
  label del módulo, registro en ambos roots.
- **Aceptación:** `dos.capabilities` responde en el daemon; `dos.start` con
  `confirmed=true` streamea y `dos.stop` corta; la pantalla SDUI replica el
  flujo; GUI y headless comparten servicio.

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
| Spoofing/amplificación mal configurada | Muy alto (terceros) | Familia marcada `high`, doble confirmación, texto que distingue resolver vs víctima, payload no persistido. |
| Saturación de la Pi Zero 2 W | UI congelada, SSH caído | Una sesión, defaults bajos, consola acotada, `buildWhen`, proceso separado y corte por duración sugerido. |
| `siege`/`mdk4` crean hijos | Huérfanos tras STOP | Supervisor con limpieza de descendientes y SIGKILL a los 5 s. |
| `IProcessRunner` no soporta env/timeout | Falta control | Supervisor con `Timer` y cancelación; no se modifica la interfaz salvo necesidad justificada. |
| Paquetes ausentes según distro | Técnicas inutilizables | Probe + estado deshabilitado con motivo; `Recommends`, no `Depends`; script tolerante. |
| Monitor mode no activo | Wireless falla | Preflight bloquea y explica; no se activa desde DoS. |
| Colisión con Handshake/captura | Tráfico y radio inestables | Aviso y confirmación; una sesión DoS; no cambiar modo de interfaz. |
| Interfaz objetivo = uplink local | Pérdida de control del equipo | Aviso en confirmación; no se bloquea (decisión del operador). |
| Root no disponible | Técnicas L4/wireless no corren | Detección y deshabilitado con `AppError` claro. |

## 14. Decisiones resueltas en este plan

1. **DHCP starvation:** `yersinia dhcp -attack 1` como primario (paquete Debian);
   `dhcpig` queda como alternativa si está instalado. No se vendoriza.
2. **Monitor mode:** se exige ya activo; Handshake es el único dueño del cambio
   de modo.
3. **Árbol de procesos:** el supervisor limpia descendientes con `pkill -P`
   antes de escalar a SIGKILL; no se cambia `IProcessRunner` en v1.
4. **Amplificación:** incluida con doble confirmación y advertencia; el objetivo
   es el amplificador y la fuente spoofeada es la víctima.

## 15. Definición de terminado

- Módulo visible en el shell y usable con touch en 480x320.
- Catálogo con las 18 técnicas y estados de disponibilidad correctos.
- Confirmación, STOP, cancelación y cleanup verificados.
- Historial Hive con retención y sin payloads.
- Paridad SDUI y control API (catálogo + start/stop/history) en GUI y daemon.
- `flutter analyze` limpio.
- `headless-reviewer` y `sdui-reviewer` en PASS.
