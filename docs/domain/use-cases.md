<!-- SPDX-License-Identifier: AGPL-3.0-or-later -->

# Dominio y casos de uso

Contrato normativo del dominio de Dry Devil. El contrato general está en
[`AGENTS.md`](../../AGENTS.md); este documento fija dónde vive la lógica y cómo
se comparte entre la UI local y los clientes remotos.

## 1. Qué es dominio y qué no

El dominio es **lo que Dry Devil decide y hace**, independiente de cómo se
muestre. Un caso de uso del dominio no sabe si lo invocó un `DdButton`, una
pantalla SDUI, un cliente Bluetooth o una TUI por SSH.

| Está en el dominio | No está en el dominio |
|---|---|
| Reglas de negocio (qué técnica aplica, cuándo se cancela, qué se persiste) | Texto de botones, colores, tema, tipografía |
| Construcción de argv y parseo de salida de una herramienta | Navegación entre pantallas, animaciones, D-pad |
| Secuencia, retry, timeout, cancelación, selección de backend | Debounce visual, formato de fecha local, scroll |
| Validación semántica de una intención del operador | Diálogos de confirmación y su copy |
| Persistencia vía repositorios | Acceso directo a Hive, `Process`, `File` o `dart:io` |

## 2. Definiciones

| Pieza | Qué es | Qué NO hace |
|---|---|---|
| **Caso de uso** | Una intención del operador (`RunNmapScan`, `StopHotspot`). Orquesta servicios y repositorios, decide, valida reglas de dominio y maneja secuencia, retry, timeout, cancelación y selección de herramienta. Input/Output tipados, sin excepciones para control de flujo. | No conoce widgets, ni `BuildContext`, ni el protocolo de transporte. No formatea texto de UI. |
| **Servicio** | Operación técnica atómica sobre una fuente: ejecutar un proceso, parsear salida, hablar con bettercap, leer un archivo. | No decide el flujo de negocio ni la secuencia entre operaciones. |
| **Repositorio** | Acceso a datos con `Query` → `Result<T>`; mapea datos crudos a entidades. | No decide reglas de negocio ni orquesta herramientas. |
| **Cubit** | Guarda estado de presentación, invoca casos de uso y mapea `XxxOutput`/`XxxFailed` al estado. | No construye argv, no parsea salida, no hace retry, no elige herramienta, no persiste. |

**Regla madre:** la lógica SIEMPRE vive en el caso de uso o el servicio, NUNCA en
el cubit, en el widget, en la pantalla SDUI, en el cliente TUI ni en el adaptador
de la control API.

## 3. Capas

```mermaid
flowchart TB
  subgraph P["presentation (Flutter, opcional)"]
    C[Componente<br/>StatefulWidget] -->|BlocBuilder| CU[Cubit<br/>XxxState]
  end
  subgraph APP["application / domain"]
    UC[Caso de uso<br/>I&lt;Nombre&gt;UseCase]
  end
  subgraph SVC["services"]
    S[Servicio<br/>IXxxService]
  end
  subgraph REP["repositories"]
    R[Repositorio<br/>IXxxRepository]
  end
  subgraph INF["integrations"]
    I[Integración<br/>IProcessRunner / Hive / Source]
  end

  CU -->|invoca, inyectado| UC
  UC -->|XxxInput → XxxOutput| S
  UC -->|XxxQuery → Result&lt;T&gt;| R
  S --> R
  R --> I
  I --> OS[Sistema operativo / Hive]

  DAEMON[dry_devil_control<br/>NDJSON v1] --> OP[IControlOperation]
  TUI[TUI dry_devil_tui<br/>propuesta] -->|NDJSON v1| DAEMON
  SDUI[SDUI / BT SPP / HTTP-WS] -->|NDJSON v1| DAEMON
  OP -->|mismo UseCase| UC
```

La segunda rama es la clave: el daemon no tiene lógica propia. Cada
`IControlOperation` es un **adaptador de transporte** que valida argumentos,
llama al mismo caso de uso que usa la UI y emite el resultado en el protocolo.

## 4. Reglas de aceptación

| ID | Regla | Criterio de aceptación |
|---|---|---|
| **R1** | Cuatro capas: **presentation** (Flutter) → **application/domain** (casos de uso en `domain/usecases/`) → **services** → **repositories** → **integrations**. | Existe la carpeta `domain/usecases/` cuando el módulo tiene lógica; las dependencias apuntan hacia adentro. |
| **R2** | La lógica de negocio SIEMPRE vive en un caso de uso o en un servicio; JAMÁS en un cubit, widget, pantalla SDUI, cliente TUI o adaptador de la control API. | Un grep de `Process(`, `argv`, `Retry`, `timeout`, `Box<` en `components/` no devuelve coincidencias. |
| **R3** | El cubit solo: guarda estado de presentación, invoca casos de uso y mapea `XxxOutput`/`XxxFailed` al estado. Nada más. | El cubit no importa `dart:io` ni `integrations/`; su `body` de método son llamadas al caso de uso y `emit`. |
| **R4** | Caso de uso = una intención del operador. Orquesta servicios/repositorios, decide, valida reglas de dominio, maneja secuencia, retry, timeout, cancelación y selección de herramienta. Input/Output tipados, sin excepciones para control de flujo. | Nombre con verbo; `XxxFailed(AppError)` cubre todos los caminos de error. |
| **R5** | Servicio = operación técnica atómica sobre una fuente. No decide el flujo de negocio ni la secuencia entre operaciones. | El servicio no llama a otros servicios para decidir un plan ni conoce estados de UI. |
| **R6** | **UI apagable**: el engine es el daemon `dry_devil_control` + dominio; Flutter es presentation opcional y se puede apagar sin perder capacidades. | El daemon arranca y responde `hello`/`catalog`/`execute` sin proceso Flutter; ninguna capacidad depende de un widget, un cubit ni un `BuildContext`. |
| **R7** | **Paridad total**: toda capacidad del engine debe poder ejercerse por la control API NDJSON (TCP `127.0.0.1:8765`, HTTP/WS `:8766`/`:8767`, Bluetooth SPP con byte de modo `0x01`) y por lo tanto desde SDUI, BT, web o la TUI. | Cada acción de pantalla SDUI tiene operación equivalente en el catálogo, o está registrada como deuda con ID; la verificación de §10 no encuentra acciones huérfanas sin ID. |
| **R8** | **TUI como cliente**: `dry_devil_tui` (propuesta, **NO implementada**) habla el mismo protocolo (`hello`/`catalog`/`execute`/`cancel`/`ping` + eventos); no reimplementa lógica. | La TUI no contiene argv, parseo de salida, validaciones de dominio ni persistencia; si una acción no está en `catalog`, no la inventa. |
| **R9** | Prohibido en domain/use cases/services/repositories: `package:flutter`, `dart:ui`, `path_provider`, acceso a display o a estado de widgets. | `flutter analyze` con el import prohibido falla; el daemon compila sin Flutter. |
| **R10** | Todo caso de uso se registra en `ioc_manager.dart` y en `remote_ui_composition.dart`, y se consume igual desde el cubit (UI local) y desde una `IControlOperation` (remoto). | La operación de control no instancia servicios por su cuenta: resuelve el caso de uso del composition root. |
| **R11** | Layout: `lib/modules/<feature>/domain/usecases/<nombre>/`. Naming: interfaz `I<Nombre>UseCase`, impl `<Nombre>UseCase`; I/O `<Nombre>Input` / `<Nombre>Output` con `<Nombre>Success` / `<Nombre>Failed(AppError)`. | Las entidades siguen en `entities/` por ahora; moverlas a `domain/entities/` es deuda abierta, no un hecho. |

## 5. Catálogo por feature

Estado al 2026-11-17. «Extraído» = la lógica ya no vive en el cubit.
«Parcial» = hay un run-service headless pero el cubit todavía compone parte del
flujo. «Pendiente» = orquesta el cubit.

| Feature (módulo) | Casos de uso propuestos | Hoy vive en | Estado |
|---|---|---|---|
| `nmap` | `RunNmapScan`, `CancelNmapScan`, `LoadNmapHistory` | `INmapRunService` (`services/nmap_run/`) + `NmapCubit`/`NmapHistoryCubit` | Parcial |
| `dos` | `StartDosAttack`, `StopDosAttack`, `BuildDosPreview`, `CheckDosCapabilities`, `LoadDosHistory` | `DosService` + `DosProcessSupervisor`, invocados por `DosCubit` y por las operaciones `dos.*` | Extraído (falta mover I/O a `domain/usecases/`) |
| `handshake` | `RunHandshakeCapture`, `StopHandshakeCapture`, `ConvertCaptureToHash`, `ListWifiTargets` | `HandshakeCubit` orquesta servicios de captura y conversión | Pendiente |
| `hashcat` | `RunHashcatJob`, `CancelHashcatJob`, `EstimateHashcatEffort` | `HashcatCubit` | Pendiente |
| `vulnerabilities` | `RunVulnerabilityScan`, `StopVulnerabilityScan`, `LoadVulnerabilityReport` | `VulnerabilitiesCubit` orquesta Naabu, HTTP, Nuclei, Nikto, Wapiti, NSE y OpenVAS | Pendiente |
| `router_audit` | `RunRouterAudit`, `CancelRouterAudit`, `FindRouterGateway` | `RouterAuditCubit` + `RouterAuditService` | Pendiente |
| `bettercap` | `RunBettercapPlan`, `StopBettercapPlan`, `DiscoverBettercapHosts` | `BettercapCubit` + runner/API REST en servicios | Pendiente |
| `software` | `CheckRequirements`, `InstallRequirement` | `SoftwareRequirementsCubit` → `SoftwareService` | Pendiente |
| `home` | `LoadSystemSummary` | `SystemInfoCubit` → `SystemInfoService` | Pendiente |
| `settings` | `LoadSettings`, `SaveSettings` | `SettingsCubit` → `SettingsService` | Pendiente |
| `wifi_hotspot` | `StartHotspot`, `StopHotspot`, `SaveHotspotConfig` | `HotspotCubit` → `HotspotService` | Pendiente |
| `openvas` | `EnsureOpenvasRuntime`, `LoadOpenvasConfig` | `OpenVasSettingsCubit` + servicios de openvas | Pendiente |
| `power` | `RunPowerAction` (apagar/reiniciar) | `PowerCubit` → `PowerService` | Pendiente |
| `remote_control` | `EnableRemoteAccess`, `DisableRemoteAccess`, `SetBluetoothShell` | `RemoteAccessCubit`/`RemoteControlCubit` + servicios `bt_shell`/`remote_access` | Pendiente |
| `control_api` | `EnableControlApi`, `RotateToken`, `LoadControlStatus` | `ControlServer`/`ControlHttpServer` compuestos en `tool/control/main.dart` | Pendiente |
| `field_control` | `LoadFieldServices`, `SetFieldService` | `FieldControlCubit` → `FieldControlService` | Pendiente |
| `debug_http` | `StartDebugHttp`, `StopDebugHttp` | `DebugHttpService` iniciado desde el bootstrap y configurado por `SettingsCubit` | Pendiente |
| `remote_ui` | `OpenRemoteScreen`, `ApplyRemoteUiEvent` | `UiScreenRegistry` + handlers del servidor de control | Pendiente |
| `wifi_client` | `ScanWifiNetworks`, `LoadWifiStatus`, `ConnectWifiNetwork`, `ReadWifiProfileSecret`, `DisconnectWifi`, `ForgetWifiNetwork` | `domain/usecases/` + `WifiClientService`/`WifiClientRepository` | Extraído |
| `trusted_devices` | `PairingRegistry` (start/confirm/refresh), `TrustProvisioningService` (request/receive/confirm/reject/status), `ApplyTrustProvisioningUseCase` | `services/` + `domain/usecases/apply_trust_provisioning/` | Extraído (el `TrustedDevicesClient` es el adaptador compartido por UI/catálogo/SDUI) |
| `shell` | — (navegación) | `AppShellCubit` | No aplica |

Ningún módulo tiene hoy `domain/usecases/`. La tabla es el destino, no el
estado. El procedimiento para auditar la paridad remota en cada release está en
§10.

## 6. Qué NO es un caso de uso

- Navegación entre pasos, apertura/cierre de paneles o selección de pestaña.
- Animaciones, transiciones, D-pad y foco.
- Tema, colores y tamaño de texto.
- Formato de texto para pantalla (fechas, unidades, truncado de consola).
- Debounce o throttle puramente visual.
- Copys de confirmación y de error (`AppError` se mapea a texto en presentation).
- Construcción de payloads SDUI o de líneas NDJSON.

## 7. Cómo se detecta un cubit contaminado

El cubit hay que partirlo cuando hace alguna de estas cosas:

| Señal en el cubit | Qué se mueve |
|---|---|
| Construye `argv` o arma un comando | Caso de uso (el servicio ejecuta) |
| Parsea stdout/stderr, XML o JSON de una herramienta | Servicio de parseo o caso de uso |
| Hace retry, timeout, backoff o espera de readiness | Caso de uso |
| Elige entre backends o herramientas (HCX 6/7, airmon, hping3/nping) | Caso de uso |
| Persiste o lee Hive directamente | Repositorio vía caso de uso |
| Decide entre caminos de negocio con `if (tool == …)` | Caso de uso |
| Mantiene un proceso vivo o un supervisor | Servicio (como `DosService`) |
| Importa `dart:io`, `integrations/` o `path_provider` | Servicio/integración |

Señales de que el cubit está sano: solo campos de estado, `emit`, llamadas al
caso de uso y mapeo `Output → State`.

## 8. Migración

Orden sugerido, uno por feature y sin big-bang:

1. Crear `domain/usecases/<nombre>/` con el contrato y el I/O copiados del
   camino actual.
2. Mover el cuerpo del cubit al caso de uso, delegando en los servicios
   existentes. No cambiar comportamiento en el mismo paso.
3. Registrar el caso de uso en `ioc_manager.dart` y en
   `remote_ui_composition.dart`.
4. Hacer que el cubit lo consuma.
5. Exponerlo por una `IControlOperation` con el mismo input (R7).
6. Documentar el flujo en `docs/features/<feature>/flow.md`.

Hasta que el paso 5 exista, la capacidad es deuda remota y se anota como tal.

## 9. Tests

Bajo demanda, según `AGENTS.md`: primero la feature debe funcionar. Cuando el
operador los pida, el test del caso de uso es unitario, sin Flutter, con fakes
de los servicios y repositorios, y cubre: camino feliz, `XxxFailed` por cada
`AppError` relevante, cancelación y timeout. El cubit se prueba con un fake del
caso de uso; no se testea dos veces la misma regla.

## 10. Verificación de paridad (por release)

Procedimiento ejecutable antes de cerrar un release o una feature con UI:

1. **Acciones que emiten las pantallas SDUI.** Las pantallas declaran acciones
   con `UiAction(type: 'event', …)`, que el cliente envía como `ui.event`.
   Enumerarlas con
   `grep -rn "UiAction(" lib/modules/remote_ui/screens/`; la verificación del
   mensaje de protocolo es `grep -rn "ui.event" lib/modules/remote_ui/screens/`
   (hoy no aparece literal en las pantallas). Cada nodo accionable es un
   candidato a operación del catálogo.
2. **Operaciones del catálogo.** Enumerarlas en
   `lib/modules/control_api/services/operations/operation_registry.dart`. Hoy
   son `nmap.scan`, `system.ping`, `field.data_port` y
   `dos.{capabilities,start,stop,history}`.
3. **Acción sin operación equivalente = deuda con ID.** Se registra en la tabla
   §6 de [`presentation.md`](presentation.md) con un ID `P<n>` de deuda. No se
   acepta «queda para después» sin ID: sin ID no está documentada y el release
   no cierra.
4. **Misma entrega.** Una acción nueva de UI o de pantalla SDUI se acompaña en el
   MISMO paso de su `IControlOperation` que invoca el mismo caso de uso.
5. **Detección de lógica en presentation** (extiende R2):
   `grep -rlE "IProcessRunner|Process\(|dart:io|Platform\." lib/modules/*/components lib/modules/remote_ui/screens`
   — cualquier coincidencia fuera de un caso de uso o de un servicio es un
   hallazgo que bloquea el cierre.

Complementos: `catalog` debe listar la operación con su módulo y argumentos
tipados; un cliente debe poder ejecutarla sin conocer la UI. La revisión de
paridad se registra en el reporte de la tarea junto con los IDs de deuda
abiertos.

## 11. Deuda documental conocida

Los `docs/features/<feature>/flow.md` y algunas `docs/features/*/plan.md`
todavía dibujan `cubit → servicio` sin caso de uso intermedio. Casos concretos:

- `docs/features/dos/plan.md`: §3 (diagrama y cadena estándar) ya se corrigió;
  quedan menciones puntuales como la aceptación del Paso 11 («GUI y headless
  comparten servicio»), que debe leerse como «comparten caso de uso».
- `docs/features/remote-ui/plan.md`: §4.1 (diagrama: el registro de pantallas
  apunta a servicios; cableado ya encaminado por `UC[Casos de uso]`, queda
  migrar los servicios directos, deuda `P21`); §8.1 ya está corregido.

Mientras esos documentos no se actualicen, la **fuente de verdad** es
[`AGENTS.md`](../../AGENTS.md) (Dominio, casos de uso y presentación) más este
documento. Un diagrama de feature que contradiga §3 y §4 es deuda documental, no
una excepción normativa: no se copia ese patrón en código nuevo y se corrige el
diagrama en el paso que toque esa feature.

