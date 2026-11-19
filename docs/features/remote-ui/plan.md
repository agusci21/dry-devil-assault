# Feature: UI remota server-driven (Remote UI)

> **Estado:** fase 0 completada; primera iteración (Nmap por BT y WiFi),
> segunda iteración (Home + menú lateral `ui.navigate`) y tercera iteración
> (Historial, Handshake y Bettercap remotos) implementadas. El contrato canónico
> vive en [`schema.md`](schema.md) y el flujo en [`flow.md`](flow.md). La
> reconexión automática del cliente y el espejo del kiosco quedan pendientes.
>
> **Uso autorizado únicamente:** equipos propios o con permiso explícito. La UI
> remota no cambia el marco legal de Dry Devil; lo extiende a un cliente móvil.

## 1. Necesidad del operador

La Pi Zero 2 W con LCD de 480x320 es incómoda para operar wizards largos y tiene
poca memoria. El operador quiere dejar la Pi **headless en la mochila** y operar
Dry Devil desde el celular, con la misma sensación de "estar corriendo Dry Devil",
sin que la UI sea idéntica: el servidor manda **qué se puede hacer** y el cliente
decide **cómo se ve** en su pantalla.

Escenarios que el diseño debe resolver:

1. **Mochila por Bluetooth.** La Pi arranca sin kiosco, el celular se conecta por
   SPP y hace un escaneo Nmap completo sin tocar la Pi.
2. **Mochila por WiFi.** El mismo flujo por WebSocket, con más ancho de banda y
   la misma semántica. El canal no cambia la lógica de la feature.
3. **Corte y reconexión.** Se cae el BT a mitad de un escaneo; al reconectar, el
   cliente ve el escaneo en curso y las líneas que se perdió.
4. **Kiosco testigo.** Si hay pantalla, muestra en modo espejo lo que el cliente
   remoto está haciendo, sin pisar el estado remoto.
5. **Compatibilidad.** Un cliente viejo que solo conoce el catálogo de acciones
   sigue funcionando; la UI remota es aditiva.

## 2. Decisiones cerradas con el operador

| Tema | Decisión |
|---|---|
| Significado de "mirror" | Paridad **funcional**, UI adaptada al dispositivo. No se replica el layout de 480x320. |
| Representación | Schema JSON de pantallas + renderer genérico en el cliente. Sin HTML/WebView. |
| Estado | **Servidor autoritativo** + parches incrementales. La Pi es dueña del wizard, la validación y los resultados. |
| Transporte | **Agnóstico al canal**. La misma sesión y el mismo schema viajan por BT, WiFi o TCP local. |
| Headless | Funciona sin kiosco. El estado y las pantallas viven en el daemon, no en widgets. |
| Espejo del kiosco | **Fuera de alcance por ahora.** No se reflejan pantallas ni eventos `impactUi` en la Pi. El streaming se usa solo para la ejecución del comando (consola/progreso). |
| Alcance de esta iteración | **Nmap, Historial, Handshake, Bettercap y Ajustes (puerto de datos USB)** de punta a punta por BT y WiFi. Vulnerabilidades, Hashcat y RouterAudit siguen en placeholders. |
| Repos | Plan único para `dry_devil`, `dry_devil_client` y referencia `microservicio-sdui`. |
| Seguridad | Igual que la control API actual (token, TLS opt-in, sesión única). Sin roles ni multiusuario. |
| Texto | Editable con teclado en el cliente; en el kiosco todo campo debe ser usable sin teclado. En fase 1 no hay texto libre (Nmap solo usa IP, enums, números y bools). |
| Artefactos | Sin descarga de `.pcap`, reportes ni wordlists. Queda para la mejora de Historial. |
| Versionado | Sin versiones de schema ni por usuario. Un único contrato fijo; cliente y servidor se despliegan juntos. `revision` es solo un contador de orden de parches, no una versión. |

## 3. Alcance

### Dentro

- Protocolo `ui.*` sobre el NDJSON existente (`v:1`), sin endpoints nuevos.
- Motor de pantallas en la Pi: registro, sesión autoritativa, reducer, parches y
  bus de eventos.
- Pantalla servidor de **Nmap** (wizard de 5 pasos, ejecución, consola,
  cancelación y resumen de resultados). **Home/System** se agrega después, en
  la misma fase.
- Renderer genérico en `dry_devil_client` para los nodos de esta iteración.
- Reconexión manual: el estado del escaneo sobrevive en el servidor y un
  `ui.open` posterior devuelve la pantalla completa.
- Composition root compartido entre kiosco y daemon headless.

### Fuera

- Vulnerabilidades, Hashcat y RouterAudit (siguen pendientes).
- Espejo del kiosco y eventos `impactUi`: no se implementan en esta iteración.
- Reconexión automática del cliente (backoff/heartbeat): el servidor conserva el
  estado para una reconexión manual; el reintento automático queda para después.
- Instalación de software desde Home (acción `apt-get`/`sudo`). Se deja para una
  segunda iteración por ser destructiva y lenta.
- Transferencia de archivos y descarga de artefactos.
- Multiusuario, scopes, sesiones persistentes en Hive o supervivencia a reboot.
- Tema dinámico enviado por el servidor, iconos remotos, imágenes y assets.
- Versiones de schema, migraciones y negociación de capacidades.
- Edición simultánea desde dos clientes (BT + WiFi a la vez). Hay un solo dueño.

## 4. Arquitectura

### 4.1 Vista general

```mermaid
flowchart LR
  subgraph Cliente["dry_devil_client (Flutter)"]
    R[Renderer SDUI]
    S[RemoteUiSession<br/>NDJSON + parches + heartbeat]
    T1[WS / WiFi]
    T2[BT SPP]
    R <--> S
    S --> T1
    S --> T2
  end

  subgraph Pi["dry_devil (headless o kiosco)"]
    B[Bus de eventos<br/>IRemoteUiBus]
    H[Hub de canales<br/>TCP / WS / BT]
    U[RemoteUiSessionService<br/>dueño del estado]
    REG[Registro de pantallas<br/>home / nmap]
    UC[Casos de uso<br/>domain/usecases]
    N[NmapWizardService<br/>puro, sin Flutter]
    RUN[NmapRunService]
    SYS[ISystemInfoService]
    SW[ISoftwareService]
  end

  T1 <--> H
  T2 <--> H
  H <--> U
  U <--> REG
  REG --> UC
  UC --> N
  UC --> SYS
  UC --> SW
  N --> RUN
  U --> B
  B --> H
```

> Nota: los servicios directos que hoy cuelgan del registro se migran a casos
> de uso (deuda `P21` en `docs/domain/use-cases.md` §11).

> El bus queda como seam de salida: en esta iteración solo publica a la
> conexión dueña. No hay consumidor de kiosco ni `impactUi`.

### 4.2 Responsabilidades

- **Transporte (control_api existente):** auth, framing NDJSON, upgrade WS,
  puente Bluetooth. No conoce pantallas ni estado de UI.
- **Hub:** asocia cada conexión NDJSON a una `sessionId` y reenvía mensajes
  `ui.*` al `RemoteUiSessionService`. Publica los eventos del bus a la conexión
  dueña.
- **RemoteUiSessionService:** dueño único del estado de UI. Valida eventos,
  serializa, aplica el reducer, incrementa `revision`, emite pantalla completa o
  parches, y mantiene el estado durante la reconexión.
- **Registro de pantallas:** mapea `screenId` → definición. Cada definición
  declara su estado inicial, construye la pantalla y reduce eventos.
- **Pantallas:** `HomeUiScreen` y `NmapUiScreen`. Son código de servidor puro;
  no importan Flutter.
- **Bus:** `IRemoteUiBus` (broadcast, filtrado por `sessionId`). En esta
  iteración el único consumidor es la conexión remota dueña; queda preparado
  para sumar vistas locales sin cambiar el núcleo.
- **Kiosco:** fuera de alcance. No consume el bus ni refleja `impactUi`.

### 4.3 Principio de canal agnóstico

El núcleo **no** sabe si el evento llegó por BT o WiFi. La única diferencia es el
adaptador que entrega bytes al framing NDJSON:

- **WiFi:** `ControlHttpServer` → WebSocket → `NDJSONCodec`.
- **BT:** `btshell.py` puentea SPP a `127.0.0.1:8765` → `ControlServer` →
  `NDJSONCodec`.
- **TCP local:** igual que BT, sin puente.

Por eso no hay lógica de UI duplicada por canal. El bus publica eventos y cada
adaptador los serializa igual. La única consideración es de **tamaño y
frecuencia** (ver §11).

## 5. Contrato de UI (schema)

### 5.1 Raíz de pantalla

```json
{
  "id": "nmap",
  "title": "Nmap",
  "revision": 12,
  "root": {
    "type": "screen",
    "children": []
  }
}
```

- `id`: identificador estable de pantalla (`home`, `nmap`).
- `title`: título para el cliente; el cliente puede usarlo en el AppBar.
- `revision`: entero monotónico. El cliente descarta parches con revisión menor o
  igual a la que ya tiene.
- `root`: árbol de nodos. Cada nodo tiene `id` opcional (obligatorio si es
  interactivo o si va a recibir parches), `type`, `props`, `children` y
  `action`.

### 5.2 Nodos de fase 1

| `type` | Props principales | Interactivo |
|---|---|---|
| `screen` | — | No |
| `header` | `title`, `subtitle`, `step`, `steps` | No |
| `section` | `title`, `collapsed` | No |
| `row` | `spacing`, `align` | No |
| `column` | `spacing` | No |
| `text` | `text`, `emphasis` | No |
| `info` | `label`, `value`, `mono` | No |
| `alert` | `severity` (`info`/`warning`/`error`), `message` | No |
| `progress` | `label`, `value` (0..1), `indeterminate` | No |
| `console` | `lines`, `max`, `autoScroll` | No |
| `divider` | — | No |
| `field` | `kind`, `label`, `value`, `hint`, `required`, `min`, `max`, `step`, `choices` | Sí |
| `button` | `label`, `style` (`primary`/`secondary`/`danger`), `enabled` | Sí |
| `actions` | — (contenedor de botones) | No |
| `list` | `items`, `emptyText` | Opcional fase 1 |

`field.kind` es **semántico**, no un widget:

| `kind` | Valor | Cliente móvil | Kiosco sin teclado |
|---|---|---|---|
| `ipv4` | `{address, prefix}` | Campo IP con teclado numérico | `DdNumberSpinner` ×4 + stepper de prefijo |
| `integer` | entero | TextField numérico + stepper | `DdNumberStepper` |
| `enum` | string | SegmentedButton o dropdown | Lista de `DdButton` |
| `bool` | bool | Switch | `DdSwitch` |
| `text` | string | TextField | Solo si hay teclado en pantalla; **no se usa en fase 1** |
| `readonly` | string | Texto | `DdInfoRow` |

Esto resuelve la regla del operador: el mismo campo se edita con teclado en el
celular y sin teclado en la Pi. El renderer decide el control, no el JSON.

### 5.3 Acciones

Toda interacción es un evento; el servidor decide qué pasa. No hay navegación
evaluada en el cliente.

```json
{"type": "event", "event": "press"}
```

El cliente manda `ui.event` con `node` y `event`. Para campos:

```json
{"node": "target", "event": "change", "value": {"address": "10.0.0.0", "prefix": 24}}
```

Eventos reservados de fase 1: `press`, `change`, `refresh`, `back`, `cancel`.
La semántica (`next`, `scan.start`, `nav.home`) la interpreta el reducer de la
pantalla, no el renderer.

### 5.4 Ejemplo: Home

```json
{
  "id": "home",
  "title": "Dry Devil",
  "revision": 3,
  "root": {
    "type": "screen",
    "children": [
      {"type": "header", "props": {"title": "Dry Devil", "subtitle": "Raspberry Pi"}},
      {"type": "section", "props": {"title": "Sistema"}, "children": [
        {"type": "info", "id": "hostname", "props": {"label": "Host", "value": "drydevil"}},
        {"type": "info", "id": "ip", "props": {"label": "IP", "value": "192.168.1.50"}},
        {"type": "progress", "id": "mem", "props": {"label": "Memoria", "value": 0.42}},
        {"type": "info", "id": "uptime", "props": {"label": "Uptime", "value": "2d 4h"}}
      ]},
      {"type": "section", "props": {"title": "Acciones"}, "children": [
        {"type": "button", "id": "open-nmap", "props": {"label": "Escanear con Nmap", "style": "primary"},
         "action": {"type": "event", "event": "press"}},
        {"type": "button", "id": "refresh", "props": {"label": "Actualizar", "style": "secondary"},
         "action": {"type": "event", "event": "refresh"}}
      ]}
    ]
  }
}
```

### 5.5 Ejemplo: Nmap, paso 1

```json
{
  "id": "nmap",
  "title": "Nmap",
  "revision": 12,
  "root": {
    "type": "screen",
    "children": [
      {"type": "header", "props": {"title": "Nmap", "subtitle": "Objetivo", "step": 1, "steps": 5}},
      {"type": "section", "props": {"title": "Objetivo"}, "children": [
        {"type": "field", "id": "target", "props": {
          "kind": "ipv4", "label": "Red objetivo", "required": true,
          "value": {"address": "192.168.1.0", "prefix": 24}
        }},
        {"type": "button", "id": "suggest", "props": {"label": "Usar mi red", "style": "secondary"},
         "action": {"type": "event", "event": "press"}}
      ]},
      {"type": "alert", "id": "validation", "props": {"severity": "error", "message": null}},
      {"type": "actions", "children": [
        {"type": "button", "id": "next", "props": {"label": "Siguiente", "style": "primary"},
         "action": {"type": "event", "event": "press"}},
        {"type": "button", "id": "home", "props": {"label": "Inicio", "style": "secondary"},
         "action": {"type": "event", "event": "press"}}
      ]}
    ]
  }
}
```

### 5.6 Parches

En vez de reenviar el árbol completo en cada tecla o línea de consola:

```json
{"v": 1, "id": "7", "type": "ui.patch",
 "screen": "nmap", "revision": 41, "ops": [
   {"op": "append", "id": "scan-console", "value": ["Nmap scan report for 192.168.1.1"]},
   {"op": "set", "id": "scan-progress", "path": "value", "value": 0.42}
 ]}
```

Operaciones:

| `op` | Efecto |
|---|---|
| `set` | Cambia `props.<path>` de un nodo. |
| `append` | Agrega un ítem al final de una lista (`console.lines`, `list.items`). |
| `remove` | Quita un nodo o un ítem por id/índice. |
| `replace` | Reemplaza un nodo completo por id. |

Reglas:

- `revision` se incrementa con **cada** mensaje (`ui.screen` o `ui.patch`).
- El cliente descarta parches viejos y, si detecta un salto, pide `ui.open` para
  resincronizar.
- La sesión coalesce cambios de campo y de progreso a ~10 Hz; la consola se
  agrupa por lote de líneas.
- `append` sobre `console` respeta `max` y recorta por la cabeza.

## 6. Protocolo

Se reutiliza el sobre NDJSON existente (`{v,id,type,payload}`) y el mismo
`ControlSession` para auth y framing.

### 6.1 Mensajes nuevos

Cliente → Pi:

| `type` | `payload` | Uso |
|---|---|---|
| `ui.open` | `{screen}` | Abre o retoma una pantalla. |
| `ui.event` | `{screen, revision, node, event, value?}` | Envía una interacción. |
| `ui.close` | `{}` | Libera el control de UI. |

Pi → cliente:

| `type` | `payload` | Uso |
|---|---|---|
| `ui.screen` | `{screen}` | Pantalla completa (apertura, cambio de paso, resync). |
| `ui.patch` | `{screen, revision, ops}` | Cambio incremental. |
| `error` | `{code, message}` | Error de protocolo (códigos de UI incluidos). |

Ejemplo de apertura:

```text
C: {"v":1,"id":"3","type":"ui.open","screen":"nmap"}
S: {"v":1,"id":"3","type":"ui.screen","screen":{...}}
```

Ejemplo de interacción:

```text
C: {"v":1,"id":"4","type":"ui.event","screen":"nmap","revision":12,"node":"next","event":"press"}
S: {"v":1,"id":"4","type":"ui.screen","screen":{...,"revision":13}}
```

`hello` se vuelve aditivo:

```json
{"v":1,"id":"1","type":"hello",
 "protocol":"dry-devil-control","version":1,"device":"...","modules":[...],
 "capabilities":["ui"],
 "ui":{"screens":[{"id":"home","title":"Dry Devil"},{"id":"nmap","title":"Nmap"}]}}
```

Un cliente que no entiende `capabilities` sigue usando `catalog` como hoy.

### 6.2 Ciclo de vida

1. El cliente conecta y recibe `hello`.
2. Si `capabilities` incluye `ui`, manda `ui.open {screen:"home"}`.
3. El servidor adquiere el **ownership** de UI y responde `ui.screen`.
4. Cada evento produce una pantalla o un parche.
5. Si el cliente abre otra pantalla, se conserva el estado de la anterior en la
   misma sesión (`Map<screenId, state>`), para volver sin perder la config.
6. Al desconectar, el estado sobrevive un **lease** de 5 minutos o hasta que
   termine la operación en curso. El escaneo Nmap sigue corriendo y bufferizando
   líneas.
7. Al reconectar, `ui.open` devuelve la pantalla actual completa: no hace falta
   replay de eventos.
8. `ui.close`, o 30 s sin `ping`, liberan el ownership.

### 6.3 Errores

| Código | Causa | Acción del cliente |
|---|---|---|
| `unknown_screen` | `screen` inexistente | Volver a Home. |
| `invalid_event` | Nodo/evento no válido para la pantalla | Pedir `ui.open` y reintentar. |
| `stale_revision` | El cliente está atrasado | El servidor manda pantalla completa; el cliente no muestra error. |
| `busy` | Otro cliente tiene el control de UI | Mostrar "otro dispositivo tiene el control". |
| `not_found` | UI remota deshabilitada | Fallback a catálogo. |
| `could_not_execute` | Fallo de Nmap/sistema | Mostrar `DdAlert`/banner con reintento. |
| `unexpected` | Error no clasificado | Igual que arriba, sin filtrar detalles crudos. |

Los errores de validación de campos **no** son errores de protocolo: viajan
dentro de la pantalla (`alert` + `field.error`) y los corrige el usuario.

### 6.4 Compatibilidad

- El sobre y los mensajes actuales (`hello`, `catalog`, `execute`, `output`,
  `progress`, `result`, `cancel`, `error`, `ping`) no cambian.
- `ui.*` es aditivo. Un servidor viejo responde `invalid_message`; el cliente
  cae al modo catálogo.
- Un cliente viejo ignora `capabilities` y sigue con `catalog`.
- No hay `version` de schema. Si el contrato cambia, se actualizan ambos repos a
  la vez. El `v:1` del sobre se mantiene.

## 7. Estado autoritativo

### 7.1 Modelo de sesión

```text
RemoteUiSession
  ownerSessionId      // conexión que tiene el control
  transport           // bt | wifi | tcp | local
  activeScreenId      // home | nmap
  revision            // contador monotónico
  screens             // Map<screenId, Object> estado tipado por pantalla
  lastSeenAt          // heartbeat / lease
  operation           // referencia a la corrida Nmap en curso, si hay
```

Solo hay una sesión de UI activa en toda la Pi. Si llega un segundo cliente:

- Si el primero está vivo → `busy`.
- Si el primero está vencido (sin `ping` 30 s) → el nuevo toma el control.

### 7.2 Máquina de Nmap

Se reutiliza el modelo existente:

- `NmapScanConfig` (`lib/modules/nmap/entities/nmap_scan_config.dart`).
- `NmapStep` (`target`, `scan`, `detection`, `advanced`, `confirm`).
- `NmapCommandBuilder` para validar y construir el comando.
- `NmapRunService` para ejecutar, parsear y persistir el historial.

Se extrae de `NmapCubit` la lógica pura que hoy vive en el cubit:

- `updateConfig`, `next/previous`, `applySuggestion` (red local).
- Validación de target/opciones (delegando en `NmapCommandBuilder`).
- Truncado de líneas y cálculo de progreso.

Nuevo servicio: `NmapWizardService` (`lib/modules/nmap/services/wizard/`), sin
`flutter_bloc`, sin `BuildContext`, sin `dart:ui`. El cubit pasa a delegar en él
para que kiosco y remoto no diverjan. `NmapRunService` ya es headless y está
cableado en el daemon; se reutiliza tal cual.

Estados de la pantalla remota:

```mermaid
stateDiagram-v2
  [*] --> Configuring
  Configuring --> Configuring: change / validate
  Configuring --> Running: scan.start (comando válido)
  Configuring --> Configuring: scan.start inválido (alert)
  Running --> Running: output / progress
  Running --> Finished: result
  Running --> Cancelled: cancel
  Finished --> Configuring: newScan
  Cancelled --> Configuring: newScan
```

Resultado:

- Al terminar, la pantalla muestra resumen (hosts, puertos abiertos, duración),
  consola completa y acciones "Nuevo escaneo" / "Inicio".
- El detalle por host y la topología quedan fuera de fase 1; el resumen y la
  consola cubren la paridad mínima. Se documenta como deuda para la fase de
  paridad total.

### 7.3 Home

- Snapshot de `ISystemInfoService` (hostname, SO, kernel, CPU, uptime, carga,
  memoria, temperatura, IPs).
- Estado de `ISoftwareService.check` (herramientas requeridas y opcionales).
- Refresco manual con `refresh`; refresco automático al abrir.
- Sin instalación de software en fase 1.
- Botón para abrir Nmap (evento `open.nmap`).

### 7.4 Reconexión

- Cliente: `ping` cada 10 s; backoff 1 → 2 → 4 → 8 → 15 s.
- Servidor: lease de 30 s sin `ping` para liberar ownership; 5 min de gracia
  para conservar el estado.
- Al reconectar: `ui.open` con la última pantalla conocida; el servidor responde
  pantalla completa y el cliente descarta su copia.
- Si el escaneo terminó mientras el cliente estaba desconectado, la pantalla
  completa ya trae el resultado y la consola bufferizada.

## 8. Servidor (`dry_devil`)

### 8.1 Módulo nuevo

```text
lib/modules/remote_ui/
  entities/
    ui_node.dart              # nodo + tipos
    ui_screen.dart            # pantalla + revisión
    ui_action.dart            # acción declarativa
    ui_patch.dart             # set/append/remove/replace
    ui_event.dart             # evento de cliente
    ui_message.dart           # payloads ui.open/ui.event/ui.screen/ui.patch
  services/
    i_remote_ui_service.dart  # open/event/close + ownership
    remote_ui_session_service.dart
    ui_screen_registry.dart   # screenId -> IRemoteUiScreen
    ui_bus.dart               # IRemoteUiBus + eventos
    ui_codec.dart             # envelope <-> mensajes ui.*
  screens/
    i_remote_ui_screen.dart   # contrato de pantalla
    home/home_ui_screen.dart
    nmap/nmap_ui_screen.dart
  components/
    remote_mirror/            # espejo del kiosco (solo lectura)
      remote_mirror_cubit.dart
      remote_mirror_panel.dart
      remote_mirror_renderer.dart
```

Contrato de pantalla:

```dart
abstract interface class IRemoteUiScreen {
  String get id;
  String get title;
  Object createState(RemoteUiContext ctx);
  Future<UiScreen> build(RemoteUiContext ctx, Object state);
  Future<UiStep> reduce(RemoteUiContext ctx, Object state, UiEvent event);
}
```

`RemoteUiContext` expone **casos de uso** (o una `IControlOperation` que invoca el
mismo caso de uso), nunca servicios, repositorios ni `dart:io`. El contexto
aporta además un canal para emitir parches en vivo (`ctx.patch(...)`), necesario
para la consola de Nmap.

`UiStep` devuelve el estado nuevo y la actualización (pantalla completa o lista
de parches). Los efectos secundarios (arrancar/cancelar Nmap, iniciar/detener una
captura, guardar ajustes) se ejecutan en el reducer invocando esos casos de uso;
la pantalla no construye argv, no parsea salidas y no persiste nada. Si un caso
de uso todavía no existe, la pantalla queda como deuda y no se cablea al
servicio.

**Deuda actual a migrar**: `settings_ui_screen.dart`, `nmap_ui_screen.dart` y
`history_ui_screen.dart` hoy importan servicios del dominio directamente
(`IFieldControlService`, `INmapRunService`/`INmapCommandBuilder`,
`INmapHistoryService`/`IHandshakeHistoryService`). Ese cableado es deuda: debe
pasar por casos de uso registrados en `ioc_manager.dart` y
`remote_ui_composition.dart`, igual que el cubit local, y no se replica en
pantallas nuevas.

### 8.2 Integración con `control_api`

- `ControlSession` recibe opcionalmente `IRemoteUiService` y `IRemoteUiBus`.
- En `handleLine`, los `type` que empiezan con `ui.` se delegan al servicio.
- El servicio publica en el bus; `ControlSession` se suscribe y reenvía solo los
  eventos de su `sessionId`.
- Si la UI remota está deshabilitada, `ui.*` → `error {code:"not_found"}`.
- `hello` añade `capabilities` y `ui.screens` de forma aditiva.

### 8.3 Composition root compartido

Hoy `lib/infrastructure/ioc_manager.dart`, `lib/infrastructure/app_bootstrap.dart`
y `tool/control/main.dart` duplican el wiring. Antes de añadir pantallas hay que
unificarlo:

- Nuevo `lib/infrastructure/control_composition.dart` que construye:
  `OperationRegistry`, `UiScreenRegistry`, `RemoteUiSessionService`,
  `RemoteUiBus`, `ControlServer`, `ControlHttpServer`.
- `ioc_manager.dart` y `tool/control/main.dart` llaman al mismo builder.
- Criterio de aceptación: el daemon y el kiosco exponen exactamente las mismas
  pantallas y operaciones.

### 8.4 Kiosco espejo (fuera de alcance)

No se implementa en esta iteración. El bus de §8.1 queda como punto de
extensión, pero el kiosco no consume pantallas ni eventos `impactUi`. El
streaming de Nmap se envía únicamente al cliente que tiene el control.

## 9. Cliente (`dry_devil_client`)

### 9.1 Motor SDUI

Se copia de `/home/faci/programas/practicas/microservicio-sdui`:

- `mobile_dynamic_ui/lib/core/sdui/` completo (parser, registry, renderer,
  contexto, dispatcher).
- `domain/entities/ui_component_node.dart` y el modelo JSON tolerante.

Adaptaciones obligatorias:

- Eliminar dependencias que no aplican (`dartz`, `http`, `mqtt_client`, `crypto`,
  `get_it`) y el resolver de perfil.
- Reemplazar `equatable` por igualdad manual si se quiere evitar una dependencia
  nueva; si se agrega, es una dependencia mínima y hay que autorizarla.
- Quitar `SduiFunctionResolver`, hashes, fallback remoto y MQTT.
- Tema fijo Material 3 del cliente; no se acepta tema por JSON.
- Navegación interna por `screenId` resuelta contra el servidor, no por rutas
  Flutter.

### 9.2 Renderer

Nuevo `lib/sdui/` en el cliente con los parsers de §5.2. Mapeo:

| Nodo | Widget del cliente |
|---|---|
| `screen` | `Scaffold` + `SafeArea` + scroll |
| `header` | Título + indicador de paso |
| `section` | `Card` con título |
| `info` | Fila etiqueta/valor |
| `alert` | `MaterialBanner` o contenedor con color por severidad |
| `progress` | `LinearProgressIndicator` |
| `console` | Lista monoespaciada con auto-scroll y límite local |
| `field ipv4` | 4 campos numéricos + prefijo, o un campo con máscara |
| `field integer` | `TextField` numérico + botones +/- |
| `field enum` | `SegmentedButton` (si caben) o `DropdownButtonFormField` |
| `field bool` | `SwitchListTile` |
| `field text` | `TextField` (solo futuro) |
| `button` | `FilledButton` / `OutlinedButton` / danger |
| `list` | `ListView.builder` |
| `divider` | `Divider` |

Reglas de UI móvil:

- Targets táctiles ≥ 48 dp.
- Un solo scroll vertical por pantalla; la consola tiene scroll propio.
- La consola no reconstruye toda la pantalla: usa un `ValueNotifier<List<String>>`
  propio y se actualiza por append.
- El resto de la pantalla se reconstruye por revisión, coalescido a 10 Hz.
- Estados de carga/errores con reintento explícito.

### 9.3 Sesión remota

Nuevo `lib/control/remote_ui_session.dart` (ChangeNotifier, sin bloc):

- Recibe bytes del `ControlChannel` actual y parsea NDJSON.
- Mantiene `UiScreen`, `revision`, `screenId`, `lines`.
- Aplica `ui.screen`/`ui.patch`, descarta parches viejos y resincroniza con
  `ui.open` si detecta un salto.
- Envía `ui.event` con debounce de 150 ms para campos.
- Heartbeat `ping` cada 10 s y reconexión con backoff.
- Expone `open(screenId)`, `sendNow(node, event, value)`, `close()`.

La pantalla nueva `lib/screens/remote_ui_page.dart` usa `ListenableBuilder` y el
renderer. `operations_page.dart` se conserva como "Modo catálogo" para
diagnóstico y fallback.

### 9.4 Flujo de conexión

1. `connect_page.dart` conecta como hoy (QR, IP manual o BT).
2. Al recibir `hello`, si `capabilities` incluye `ui`, manda
   `ui.open {screen:"home"}` y navega a `RemoteUiPage`.
3. Si no, navega al `operations_page.dart` actual.
4. La navegación entre Home y Nmap la decide el servidor con `ui.screen`.
5. Al volver atrás, se manda `ui.event` (`nav.home`), no se hace pop local.

## 10. Seguridad

Se mantiene el modelo actual:

- Token Bearer en HTTP/WS; token en el QR de pareo.
- TLS opt-in con certificado autofirmado.
- BT por SPP con el byte de modo `0x01`.
- Sesión única de control y ahora ownership único de UI.

Recomendaciones que no bloquean la fase 1 (documentar en `protocol.md`):

- Con UI remota activa, exigir token aunque el operador lo haya desactivado.
- Mantener TLS activo en WiFi fuera de una red de confianza.
- No exponer la UI remota en `0.0.0.0` sin token.
- Registrar en el log del daemon `screenId`, `node` y resultado de cada evento
  (sin valores sensibles).

No se añaden roles, scopes, expiración de token ni auditoría firmada.

## 11. Memoria y rendimiento

Objetivos para Pi Zero 2 W (512 MB):

| Métrica | Objetivo |
|---|---|
| Delta de RSS del daemon con UI remota idle | < 15 MB |
| Pantalla completa típica | < 16 KB |
| Parche típico | < 512 B |
| Frecuencia de parches | ≤ 10 Hz (coalescido) |
| Consola en servidor | 2000 líneas × 512 caracteres, recorte por cabeza |
| Estado por sesión | solo Home + Nmap; sin historial completo en RAM |
| Latencia de tecla en BT | < 300 ms percibidos |

Medidas:

- Parches, no árbol completo, salvo cambio de paso/pantalla.
- `append` de consola por lote; sin rebuild de toda la pantalla.
- Un solo dueño de UI; no hay estado por usuario.
- Reutilizar `NmapRunService`, que ya limita y parsea sin Flutter.
- No copiar al cliente el historial completo ni el reporte XML; solo el resumen
  que la pantalla necesita.
- Medir con `ps_mem`/`smem` antes y después de un escaneo de 10 minutos.

## 12. Plan de implementación

Cada paso está pensado para un `implementer` (un solo escritor a la vez). Los
tests se agregan al final si el operador los pide; el gate
`./scripts/check_full.sh` no es requisito de esta planificación.

### Fase 0 — Contrato y licencia

**P0.1 — Documento de contrato y fixtures**

- Crear `docs/features/remote-ui/flow.md` (diagrama de §4), `schema.md` (nodos,
  eventos, parches) y `fixtures/` con los JSON de Home, Nmap paso 1 y un parche.
- Actualizar `docs/features/README.md`.
- Criterio: los ejemplos son copiables, válidos y cubren todos los nodos de §5.

**P0.2 — Licencia del motor SDUI**

- Confirmar titularidad de `microservicio-sdui` o autorización para reutilizarlo.
- Si se copia, agregar cabecera AGPL-3.0 a cada archivo nuevo y dejar constancia
  en `docs/features/remote-ui/plan.md` (sección de referencias).
- Criterio: no entra al repo ningún archivo sin licencia compatible.

### Fase 1 — Servidor headless

**S1 — Entidades y codec `ui.*`**

- `ui_node`, `ui_screen`, `ui_action`, `ui_patch`, `ui_event`, `ui_message`.
- Serialización/deserialización tolerante y `ui_codec`.
- Criterio: un test manual de ida/vuelta produce el mismo JSON; un mensaje
  desconocido sigue devolviendo `invalid_message`.

**S2 — Registro, sesión y bus**

- `IRemoteUiScreen`, `UiScreenRegistry`, `RemoteUiSessionService`, `IRemoteUiBus`.
- `HomeUiScreen` con hostname, estado de la UI remota y acceso a Nmap.
  `ISystemInfoService` + `ISoftwareService.check` quedan para completar
  Home/System en una iteración posterior.
- Ownership, `revision`, estado por pantalla y lease.
- Criterio: con un canal fake, `ui.open home` devuelve Home; `refresh` emite
  parches; dos clientes → `busy`.

**S3 — Integración con `control_api`**

- `ControlSession` delega `ui.*`; `hello` anuncia `capabilities`.
- Mapeo de `AppError` al sobre `error` estándar.
- Criterio: por TCP local, `ui.open`/`ui.event` funcionan sin tocar transportes.

**S4 — Composition root compartido**

- `control_composition.dart`; migrar `ioc_manager.dart` y `tool/control/main.dart`.
- Criterio: daemon y kiosco listan las mismas pantallas y operaciones.

**S5 — `NmapWizardService` puro**

- Extraer de `NmapCubit` validación, navegación de pasos, sugerencia de red local,
  truncado y progreso.
- Hacer que `NmapCubit` delegue (sin cambiar su API pública).
- Criterio: el kiosco se comporta igual; el servicio se puede invocar sin
  `flutter_bloc`.

**S6 — Pantalla Nmap: configuración**

- `NmapUiScreen` con los 5 pasos, campos de §5.5, validación y comando.
- Eventos `press`/`change`, pantalla completa al cambiar de paso, parches en
  campos.
- Criterio: se puede llegar a "Confirmar" y ver el comando generado.

**S7 — Pantalla Nmap: ejecución**

- Arrancar `NmapRunService`, emitir `append` de consola y `set` de progreso.
- Cancelar, terminar, resumen de resultados y "Nuevo escaneo".
- Criterio: escaneo real de `127.0.0.1` y de la red local; cancelación a mitad.

**S8 — Reconexión y resync**

- Buffer de consola, lease, takeover y pantalla completa al reconectar.
- Criterio: cortar el socket a mitad del escaneo, reconectar y ver el estado.

**S9 — Kiosco (diferido)**

- No se implementa. El bus queda listo para una vista local futura.

### Fase 2 — Cliente Flutter

**C1 — Copiar y sanear el motor SDUI**

- Copiar `core/sdui`, quitar dependencias que no aplican, compilar.
- Criterio: el cliente renderiza el fixture de Home sin red.

**C2 — Parsers Dry Devil**

- Implementar los nodos de §5.2 y el mapeo de §9.2.
- Criterio: los tres fixtures se ven correctamente en modo local.

**C3 — `RemoteUiSession`**

- NDJSON, `ui.screen`/`ui.patch`, revisión, heartbeat, backoff, resync.
- Criterio: con un servidor fake, aplicar un parche no rompe el orden y un corte
  se recupera solo.

**C4 — Conexión y navegación**

- `hello` con `ui`, `ui.open home`, `RemoteUiPage`, fallback a catálogo.
- Criterio: por WiFi y por BT se llega a Home.

**C5 — Home y Nmap en el celular**

- Formularios, indicador de pasos, consola con auto-scroll, cancelar, resumen.
- Criterio: escaneo completo desde el celular sin tocar la Pi.

**C6 — Validación en dispositivos**

- Probar BT y WiFi, reconexión, rotación y pantallas chicas.
- Criterio: la demo de §13 se ejecuta de punta a punta.

### Fase 3 — Endurecimiento (opcional, posterior)

- Métricas de memoria y throughput BT; ajuste de coalescing.
- "Tomar control" desde el kiosco.
- Más pantallas (Handshake, Hashcat, …) reutilizando el registro.
- Descarga de artefactos y paridad de Historial.
- Tests y gate completo si el operador lo pide.

## 13. Criterios de aceptación (demo)

1. La Pi arranca **sin kiosco** con `dry-devil-control`.
2. El cliente se conecta **por BT**, ve Home con hostname, IP, memoria y estado
   del software.
3. Abre Nmap, elige `192.168.1.0/24`, tipo de escaneo y ejecuta.
4. La consola avanza en el celular; el progreso y el elapsed se actualizan; el
   botón Cancelar detiene el escaneo.
5. Al terminar, ve el resumen (hosts, puertos abiertos, duración) y puede iniciar
   otro escaneo o volver a Home.
6. Se corta el BT a mitad de un escaneo; al reconectar y abrir Nmap, el escaneo
   sigue y la consola muestra lo ocurrido mientras estaba desconectado.
7. Se repite el flujo **por WiFi/WS** con el mismo resultado.
8. Un cliente viejo sigue viendo el catálogo `nmap.scan` y ejecutando acciones.
9. El delta de memoria del daemon se mantiene dentro del objetivo de §11.
10. La UI del kiosco **no** cambia ni refleja la sesión remota.

## 14. Riesgos y mitigaciones

| Riesgo | Impacto | Mitigación |
|---|---|---|
| La lógica del wizard Nmap vive en `NmapCubit` | Alto: duplicar o romper el kiosco | `NmapWizardService` puro + cubit delegando, con la misma API pública. |
| Dos clientes (BT y WiFi) pelean por el estado | Alto: parches cruzados | Ownership único + `busy` + lease por heartbeat. |
| BT lento o con timeouts | Medio: UX entrecortada | Parches chicos, coalescing 10 Hz, consola por lotes, medir throughput real. |
| `tool/control/main.dart` se desincroniza del IoC | Alto: pantallas faltantes en headless | Composition root compartido (S4). |
| Copiar SDUI sin licencia | Legal | P0.2 antes de copiar. |
| Renderer duplicado (cliente y kiosco) | Medio: divergencia visual | Schema semántico único + fixtures compartidos + renderers finos. |
| Consola crece sin límite | Medio: RAM en Pi | `max` 2000, línea 512, append con recorte. |
| Estado perdido al reiniciar la Pi | Bajo: aceptado | Documentado; el historial Nmap ya persiste en Hive. |
| El cliente viejo no entiende `ui.*` | Bajo | Aditivo + fallback a catálogo. |
| Texto libre en el kiosco sin teclado | Medio: no aplica en fase 1 | Fase 1 no tiene texto libre; si aparece, exigir teclado en pantalla o preset. |
| Instalar software desde Home | Alto: operación destructiva | Fuera de alcance; se planifica aparte. |

## 15. Preguntas abiertas (menores, no bloquean)

1. **Gracia de sesión:** ¿5 minutos es suficiente para reconectar, o conviene
   mantener el estado hasta que termine el escaneo? Propuesta: 5 min o fin de la
   operación, lo que ocurra primero.
2. **Home/software:** ¿la fase 1 solo muestra el estado, o también permite
   instalar? Propuesta: solo lectura; instalación en la fase de paridad.
3. **Modo catálogo:** ¿se conserva visible o se esconde tras un menú de
   diagnóstico? Propuesta: conservarlo accesible como fallback.
4. **Resultados Nmap:** ¿el resumen + consola alcanza para la fase 1, o hace falta
   la lista de hosts desde el inicio? Propuesta: resumen + consola; lista de
   hosts en la fase de paridad.
5. **Kiosco:** confirmado fuera de alcance. No hay espejo ni `impactUi` por
   ahora.

## 16. Referencias

- Contrato actual: [`docs/features/control-api/protocol.md`](../control-api/protocol.md).
- Flujo actual: [`docs/features/control-api/flow.md`](../control-api/flow.md).
- Roadmap de campo: [`docs/deployment.md`](../../deployment.md).
- Nmap headless: `lib/modules/nmap/services/nmap_run/nmap_run_service.dart`.
- Nmap wizard actual: `lib/modules/nmap/components/nmap_panel/cubit/nmap_cubit.dart`.
- Sistema: `lib/modules/home/services/system_info/system_info_service.dart`.
- Software: `lib/modules/software/services/software/software_service.dart`.
- Bus de operaciones existente: `lib/modules/control_api/services/operations/operation_ui_bus.dart`.
- Cliente: `/home/faci/programas/practicas/raspberry-pi/dry_devil_client`.
- Base SDUI de referencia: `/home/faci/programas/practicas/microservicio-sdui`
  (motor Flutter en `mobile_dynamic_ui/lib/core/sdui/`).

## 17. Estado de implementación (iteraciones 1–3)

Implementado y verificado:

- **Servidor** (`dry_devil`): módulo `lib/modules/remote_ui/` con entidades,
  registro, sesión autoritativa, bus y pantalla `nmap`; integración en
  `ControlSession`, `ControlServer`, `ControlHttpServer`, `ioc_manager.dart` y
  `tool/control/main.dart`.
- **Home y menú lateral (iteración 2)**: `HomeUiScreen` (hostname, estado de la
  UI remota y acceso a Nmap), `PlaceholderUiScreen` para los módulos sin
  pantalla real y menú `nav` server-driven en todas las pantallas. El catálogo
  de `hello` anuncia las 9 pantallas de `remoteUiModules`.
- **Historial remoto (iteración 3)**: `HistoryUiScreen` lee los historiales
  persistidos de Nmap y handshakes, permite alternar pestañas, refrescar,
  paginar y ver detalle. Solo lectura; sin borrado ni descarga de artefactos.
- **Handshake remoto (iteración 3)**: `HandshakeUiScreen` reproduce el wizard
  (entorno, interfaz, objetivo/escaneo, opciones, confirmación), inicia y
  detiene la captura, muestra consola/estadísticas en vivo, convierte, guarda
  el historial y restaura la interfaz a managed. Es headless y no importa el
  cubit.
- **Bettercap remoto (iteración 3)**: `BettercapUiScreen` maneja motor,
  descubrimiento y refresco de hosts, selección de objetivos, plan con
  técnicas/duración/export, validación, start/stop e historial de runs. Usa
  polling en lugar del stream de eventos en esta iteración.
- **Listas interactivas en el cliente**: los ítems de `list` aceptan `value`,
  `selected` y `action` (`event`/`navigate`); el renderer emite el evento con el
  valor del ítem. Contrato documentado en `schema.md`.
- **Composition root puro**: `lib/infrastructure/remote_ui_composition.dart`
  construye pantallas y operaciones sin Flutter; el daemon lo usa y sigue
  compilando con `dart compile exe`. `DirectoryHcxCaptureFiles` reemplaza a
  `path_provider` en el daemon.
- **Navegación**: mensaje `ui.navigate {screen, target}` resuelto por el
  servicio con `open`; acción de nodo `{"type":"navigate","target":"…"}`. El
  reducer de la pantalla no ve la navegación.
- **Cliente** (`dry_devil_client`): `lib/sdui/` (modelo + renderer),
  `lib/control/remote_ui_session.dart` y `lib/screens/remote_ui_page.dart`;
  entrada por Bluetooth ("Dry Devil") y WiFi (Conectar), dejando "Operaciones"
  como catálogo de respaldo.
- **Contrato**: `schema.md`, `flow.md` y fixtures JSON.
- **Verificación**: `flutter analyze` limpio en ambos repos; tests de
  `control_api` (141) y del cliente (34) verdes; smoke real por TCP con `hello`,
  `ui.open`, wizard de 5 pasos, escaneo Nmap real, consola, resultado, `busy`
  para un segundo cliente y reanudación tras reconectar. Smoke de navegación:
  `hello` con 9 pantallas, `ui.open home`, `ui.navigate` a `nmap`, a un
  placeholder y vuelta a `home`, comprobando `nav.selected`.
- **Streaming de Nmap**: el comando remoto agrega `-v` y `--stats-every 2s`.
  Contra `192.168.54.0/24` los parches llegaron a los 0.17 s, 2.60 s, 2.76 s…
  y el resultado final a los 7.66 s, en lugar de todo junto al final.
- **Anticongelamiento del cliente**: timeout de `hello` (8 s, 1 reintento),
  timeout de pantalla (10 s, 1 reintento), watchdog de 35 s sin datos,
  heartbeat de 10 s y diálogo de diagnóstico con el log NDJSON. La cola de
  escritura del servidor ya no se envenena si un `sendLine` falla.
- **Menú lateral**: Drawer server-driven desde `nav`, con Inicio, Nmap y
  placeholders para los otros 7 módulos; `ui.navigate` cambia la pantalla sin
  pasar por el reducer.
- **Compatibilidad cliente↔daemon**: el cliente elige `home` solo si está en
  `hello.ui.screens`; si el daemon es anterior al menú, abre la primera
  pantalla anunciada. Ante un `unknown_screen` inicial, reintenta una vez con
  `nmap`. Esto evita el error al actualizar solo el APK y no el daemon.

Pendiente para la próxima iteración:

- Implementar las pantallas reales de Vulnerabilidades, Hashcat y Auditoría de
  router (siguen como placeholders). Ajustes ya expone el puerto de datos USB.
- Operaciones equivalentes en el catálogo de control API para Historial,
  Handshake y Bettercap (hoy viven en la UI remota; `nmap`, `system` y `field`
  son las operaciones genéricas actuales).
- Reconexión automática del cliente (heartbeat ya implementado; falta backoff y
  reabrir el canal BT/WS).
- Espejo del kiosco e `impactUi` (explícitamente fuera de alcance).
- Verificación en Pi real por BT y WiFi con la app Android instalada.
- Transferencia de artefactos (`.22000`, reportes, PCAP) y descarga de archivos.
