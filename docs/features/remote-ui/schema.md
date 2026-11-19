# Contrato de UI remota (Remote UI v1)

Contrato fijo que viaja por el mismo sobre NDJSON de la control API. No hay
versionado de schema: servidor y cliente se despliegan juntos. `revision` es un
contador de orden de parches, no una versión.

> El sobre `ControlEnvelope` **aplana** el payload:
> `{"v":1,"id":"3","type":"ui.open","screen":"nmap"}`. Los ejemplos de abajo
> usan esa forma real, no un objeto `payload` anidado.

## Mensajes

### Cliente → Pi

| `type` | Campos | Uso |
|---|---|---|
| `ui.open` | `screen` | Abre o retoma una pantalla. |
| `ui.navigate` | `screen`, `target` | Cambia de módulo desde el menú lateral. |
| `ui.event` | `screen`, `revision`, `node`, `event`, `value?` | Interacción. |
| `ui.close` | — | Libera el control de UI. |

### Pi → cliente

| `type` | Campos | Uso |
|---|---|---|
| `ui.screen` | `screen: {id,title,revision,root}` | Pantalla completa. |
| `ui.patch` | `screen`, `revision`, `ops[]` | Cambio incremental. |
| `hello` | `capabilities`, `ui.screens` | La UI remota está disponible. |
| `error` | `code`, `message` | Error de protocolo (ver `flow.md`). |

`hello` es aditivo; el resto de los campos existentes no cambia.

```json
{"v":1,"id":"1","type":"hello","protocol":"dry-devil-control","version":1,
 "device":"drydevil","modules":["nmap","system"],
 "capabilities":["ui"],"ui":{"screens":[{"id":"nmap","title":"Nmap"}]}}
```

## Pantalla

```json
{
  "id": "nmap",
  "title": "Escaneo de redes",
  "revision": 12,
  "nav": [
    {"id": "home", "label": "Inicio", "icon": "home", "selected": false},
    {"id": "nmap", "label": "Escaneo de redes", "icon": "radar", "selected": true},
    {"id": "settings", "label": "Ajustes", "icon": "settings", "selected": false}
  ],
  "root": {"type": "screen", "children": []}
}
```

- `id`: identificador estable (`home`, `nmap`, …).
- `title`: título para el AppBar del cliente.
- `revision`: entero monotónico; el cliente descarta parches ≤ a su revisión.
- `nav`: menú lateral server-driven. El cliente lo renderiza como `Drawer`.
  `selected` marca el módulo activo. Si falta, no se muestra el menú.
- `root`: árbol de nodos.

### Módulos del menú

| `id` | Label | Estado |
|---|---|---|
| `home` | Inicio | Implementado (landing; incluye el selector de Redes WiFi) |
| `wifi` | Redes WiFi | Implementado (cliente WiFi: escanear, conectar, desconectar, olvidar) |
| `nmap` | Escaneo de redes | Implementado |
| `history` | Historial | Placeholder |
| `vulnerabilities` | Vulnerabilidades | Placeholder |
| `handshake` | Captura de handshakes | Implementado (airmon/hcx; aviso de inyección en captura) |
| `hashcat` | Hashcat | Placeholder |
| `bettercap` | Bettercap | Placeholder |
| `router_audit` | Auditoría de router | Placeholder |
| `settings` | Ajustes | Implementado (puerto de datos USB) |

Los placeholders devuelven una pantalla con "Módulo en preparación" y un botón
para volver a Inicio. El cliente abre `home` al conectar.

## Nodo

```json
{
  "id": "target",
  "type": "field",
  "props": {"kind": "text", "label": "Objetivo", "value": "192.168.1.0/24"},
  "action": {"type": "event", "event": "change"},
  "children": []
}
```

- `id`: obligatorio en nodos interactivos y en los que reciben parches.
- `type`: ver tabla de nodos.
- `props`: mapa libre; cada tipo lee sus claves.
- `action`: solo en nodos interactivos.
- `children`: solo en contenedores.

## Nodos de esta iteración

| `type` | Props | Interactivo |
|---|---|---|
| `screen` | — | No |
| `header` | `title`, `subtitle`, `step`, `steps` | No |
| `section` | `title` | No |
| `row` | `spacing` | No |
| `column` | `spacing` | No |
| `text` | `text`, `emphasis` | No |
| `info` | `label`, `value`, `mono` | No |
| `alert` | `severity` (`info`/`warning`/`error`), `message` | No |
| `progress` | `label`, `value` (0..1), `indeterminate` | No |
| `console` | `lines` (array de strings), `max` | No |
| `divider` | — | No |
| `field` | `kind`, `label`, `value`, `hint`, `placeholder`, `min`, `max`, `choices` | Sí (`change`) |
| `button` | `label`, `style` (`primary`/`secondary`/`danger`), `enabled` | Sí (`press`) |
| `actions` | — | No |
| `list` | `items` (`[{title, subtitle, value?, selected?, action?}]`), `emptyText` | Sí (ítems con `action`) |

### Items de `list`

Cada entrada de `props.items` es un objeto con:

```json
{
  "title": "Texto principal",
  "subtitle": "Texto secundario opcional",
  "value": "id-del-registro",
  "selected": true,
  "action": {"type": "event", "event": "history.open"}
}
```

- `value` viaja como `ui.event.value` cuando se toca el ítem.
- `selected` marca el ítem con un check visual.
- `action.type` puede ser `event` (por defecto) o `navigate` con `target`.
- Sin `action`, el ítem no es interactivo y se renderiza como texto.

### `field.kind`

| `kind` | Valor | Cliente móvil | Kiosco sin teclado (futuro) |
|---|---|---|---|
| `text` | string | `TextField` | Teclado en pantalla o presets |
| `integer` | int o `null` | `TextField` numérico | `DdNumberStepper` |
| `enum` | string | Dropdown / segmented | Lista de `DdButton` |
| `bool` | bool | `Switch` | `DdSwitch` |

`choices` en un `enum` es una lista de `{"value":"tcpSyn","label":"TCP SYN"}`.
`min`/`max` solo aplican a `integer`.

### Metadata de formato en `text`

Un campo `kind: "text"` puede incluir metadata opcional de formato. No es un
`kind` nuevo: un cliente que no la conozca la ignora y sigue mostrando el campo
como texto editable.

| Prop | Tipo | Uso |
|---|---|---|
| `format` | string | `"mac"` para una MAC `aa:bb:cc:dd:ee:ff`. |
| `bytes` | int | Cantidad de bytes esperados (`6` para MAC). |
| `separator` | string | Separador canónico (`":"` para MAC). |

Ejemplo:

```json
{"id": "param:bssid", "type": "field",
 "props": {"kind": "text", "format": "mac", "label": "BSSID",
           "value": "", "bytes": 6, "separator": ":", "enabled": true},
 "action": {"type": "event", "event": "change"}}
```

El cliente puede dividir el valor en seis editores de byte; si no, manda el
texto completo por `ui.event.value`. El servidor valida la MAC igual en ambos
caminos y responde con el error normalizado si es inválida.

### Pantalla Ajustes (puerto de datos)

La pantalla `settings` expone el único puerto de datos USB de la Pi cuando el
equipo lo soporta (`supported`):

- `field` con `id: "data-port-mode"`, `kind: "enum"`, `label` "Modo del
  puerto", `value` actual (`gadget`/`host`) y `choices` con las etiquetas
  `Gadget (PC/celular)` y `Host (teclado/mouse)`; su acción es
  `{"type":"event","event":"change"}`.
- `button` con `id: "data-port-apply"`, `label: "Aplicar"`, `style: "primary"`
  y acción `{"type":"event","event":"press"}`.
- Si el cambio pendiente necesita reinicio, se agrega un `alert` con
  `severity: "warning"` y el mensaje `Reiniciá la Pi para aplicar el cambio.`,
  más un botón `data-port-reboot` (`Reiniciar para aplicar`). Al pulsarlo se
  muestra otro `alert` de confirmación y los botones
  `data-port-reboot-confirm` (`Confirmar reinicio`, `style: "danger"`) y
  `data-port-reboot-cancel` (`Cancelar`). Confirmar ejecuta el reinicio por el
  servicio de control; la conexión remota puede cortarse.

En equipos sin puerto único (`supported` falso) o sin el script instalado
(`installed` falso) no se envían el campo ni los botones: solo un `text`
explicativo y un `info` con el estado. Los errores de lectura/aplicación se
muestran siempre en un `alert`, incluso cuando el equipo no soporta el cambio.

## Acciones

Toda interacción es un evento; el servidor decide.

- Botón de acción: `{"type":"event","event":"press"}`. Algunas pantallas
  emiten directamente el id semántico del nodo
  (p. ej. `{"event":"handshake.scan"}` o `{"event":"wifi.connect"}`); el
  reducer de la pantalla decide qué convención acepta.
- Campo: `{"type":"event","event":"change"}` (o el id semántico del campo,
  p. ej. `{"event":"wifi.password"}`).
- Botón de navegación: `{"type":"navigate","target":"nmap"}`. El cliente manda
  `ui.navigate`; no pasa por el reducer de la pantalla.

El cliente manda:

```json
{"v":1,"id":"4","type":"ui.event","screen":"nmap","revision":12,
 "node":"next","event":"press"}
```

```json
{"v":1,"id":"5","type":"ui.event","screen":"nmap","revision":13,
 "node":"target","event":"change","value":"10.0.0.0/24"}
```

```json
{"v":1,"id":"6","type":"ui.navigate","screen":"home","target":"nmap"}
```

La semántica (`next`, `scan.start`, `scan.cancel`, …) vive en el reducer de la
pantalla. El renderer no la conoce. `ui.navigate` lo resuelve el servicio de UI
cambiando la pantalla activa.

## Parches

```json
{"v":1,"id":"7","type":"ui.patch","screen":"nmap","revision":41,
 "ops":[
   {"op":"append","id":"scan-console","value":["Nmap scan report for 10.0.0.1"]},
   {"op":"set","id":"scan-progress","path":"value","value":0.42}
 ]}
```

| `op` | Campos | Efecto |
|---|---|---|
| `set` | `id`, `path`, `value` | Cambia `props.<path>` del nodo. |
| `append` | `id`, `value`, `max?` | Agrega ítems a una lista (`console.lines`). `max` recorta por la cabeza. |
| `replace` | `id`, `node` | Reemplaza el nodo completo. |

Reglas:

- `revision` se incrementa con cada `ui.screen` o `ui.patch`.
- El cliente descarta parches con `revision <=` la actual.
- Si detecta un salto de revisión, manda `ui.open` para resincronizar.
- La consola del servidor se recorta a `max` líneas; la del cliente también.
- El servidor agrupa líneas de consola en lotes de ~100 ms antes de emitir.

## Ejemplo mínimo: paso 1 de Nmap

```json
{
  "id": "nmap",
  "title": "Nmap",
  "revision": 1,
  "root": {
    "type": "screen",
    "children": [
      {"type": "header",
       "props": {"title": "Nmap", "subtitle": "Objetivo", "step": 1, "steps": 5}},
      {"type": "section", "props": {"title": "Objetivo"}, "children": [
        {"id": "target", "type": "field",
         "props": {"kind": "text", "label": "Objetivo (IP, CIDR, rango o nombre)",
                   "value": "192.168.1.0/24",
                   "hint": "Ej.: 192.168.1.0/24, 10.0.0.1-20 o host.local"},
         "action": {"type": "event", "event": "change"}},
        {"id": "exclude", "type": "field",
         "props": {"kind": "text", "label": "Excluir objetivos", "value": ""},
         "action": {"type": "event", "event": "change"}}
      ]},
      {"id": "validation", "type": "alert",
       "props": {"severity": "error", "message": null}},
      {"type": "actions", "children": [
        {"id": "next", "type": "button",
         "props": {"label": "Siguiente", "style": "primary"},
         "action": {"type": "event", "event": "press"}}
      ]}
    ]
  }
}
```

## Ejemplo: ejecución

```json
{
  "id": "nmap",
  "title": "Nmap",
  "revision": 20,
  "root": {
    "type": "screen",
    "children": [
      {"type": "header",
       "props": {"title": "Nmap", "subtitle": "Ejecutando", "step": 5, "steps": 5}},
      {"id": "scan-progress", "type": "progress",
       "props": {"label": "Escaneo en curso", "indeterminate": true}},
      {"id": "scan-command", "type": "info",
       "props": {"label": "Comando", "value": "nmap -T3 192.168.1.0/24", "mono": true}},
      {"id": "scan-console", "type": "console",
       "props": {"lines": [], "max": 2000}},
      {"type": "actions", "children": [
        {"id": "scan.cancel", "type": "button",
         "props": {"label": "Cancelar", "style": "danger"},
         "action": {"type": "event", "event": "press"}}
      ]}
    ]
  }
}
```

## Compatibilidad

- El sobre `v:1` y los mensajes `hello`/`catalog`/`execute`/`output`/`progress`/
  `result`/`cancel`/`error`/`ping` siguen igual.
- `ui.*` es aditivo. Un servidor sin UI responde `error invalid_message` o no
  anuncia `capabilities:["ui"]`; el cliente muestra un aviso.
- Un cliente viejo ignora `capabilities` y usa el catálogo como hoy.
- El cliente abre `home` solo si aparece en `hello.ui.screens`; si no, abre la
  primera pantalla anunciada (por ejemplo `nmap` en un daemon anterior al menú).
  Si el servidor responde `unknown_screen` antes de tener una pantalla, el
  cliente reintenta una vez con `nmap`. El log de diagnóstico muestra las
  pantallas anunciadas y el reintento.
