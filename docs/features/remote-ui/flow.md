# Feature: UI remota server-driven (Remote UI)

> **Alcance de esta iteración:** Nmap por Bluetooth y WiFi, más Home y el menú
> lateral server-driven (`ui.navigate`). Los módulos del menú sin pantalla real
> responden con un placeholder. El espejo del kiosco y los eventos `impactUi`
> quedan fuera. Ver [`plan.md`](plan.md).

## Flujo de usuario

1. El operador conecta `dry_devil_client` a la Pi por Bluetooth (SPP) o WiFi
   (WebSocket).
2. El cliente manda `hello`; la Pi responde con `capabilities: ["ui"]` y la
   lista completa de pantallas (`home`, `nmap` y los placeholders).
3. El cliente manda `ui.open {screen: "home"}`.
4. La Pi adquiere el control de UI y responde `ui.screen` con Home y el menú
   lateral (`nav`), con `home` marcado como `selected`.
5. El operador toca un módulo del menú; el cliente manda
   `ui.navigate {screen: "home", target: "nmap"}`. La Pi cambia la pantalla
   activa y responde `ui.screen` de Nmap con `nav.selected: "nmap"`.
6. El cliente edita el objetivo y toca `Siguiente`; manda `ui.event`. La Pi
   valida y responde con la pantalla del paso siguiente o con un `alert` de
   validación.
7. En `Confirmar`, el cliente toca `Escanear`. La Pi construye el comando, lo
   valida y arranca `NmapRunService`.
8. Mientras corre, la Pi manda `ui.patch` con las líneas de consola y el estado.
   El cliente no vuelve a pedir la pantalla.
9. Al terminar, la Pi manda `ui.screen` con el resumen (hosts, puertos abiertos,
   código de salida) y la consola completa.
10. El botón `Inicio` de la pantalla de configuración o del menú vuelve a Home
    con `ui.navigate {target: "home"}`. Un módulo sin pantalla real (por
    ejemplo `hashcat`) devuelve un placeholder con el mismo botón.
11. Si el operador corta el enlace, el escaneo sigue en la Pi. Al reconectar y
    abrir `nmap`, la Pi devuelve la pantalla completa con lo ocurrido.

## Menú lateral (`nav`)

- Lo construye el servidor (`RemoteUiService._decorate`) en **todas** las
  pantallas: `open`, resync por revisión, resultado de un evento y
  `_emitScreen`.
- Orden y etiquetas en `remoteUiModules` (`entities/ui_navigation.dart`):
  `home`, `nmap`, `history`, `vulnerabilities`, `handshake`, `hashcat`,
  `bettercap`, `router_audit`, `settings`.
- `selected` es `true` en el módulo cuyo `id` coincide con la pantalla.
- Los botones de navegación no pasan por el reducer: el cliente manda
  `ui.navigate` y el servidor resuelve el cambio de pantalla con `open`.

```mermaid
flowchart LR
  H[Home<br/>nav.selected: home] -->|ui.navigate target: nmap| N[Nmap<br/>nav.selected: nmap]
  N -->|ui.navigate target: home| H
  N -->|ui.navigate target: hashcat| P[Placeholder<br/>nav.selected: hashcat]
  P -->|ui.navigate target: home| H
```

> **Salida en vivo:** el comando remoto agrega `-v` y `--stats-every 2s` para
> que Nmap emita puertos descubiertos y progreso mientras escanea. Si el
> objetivo es un solo host o el escaneo termina en menos de un segundo, el
> reporte puede llegar completo al final; eso es comportamiento normal de Nmap,
> no un problema del stream.

## Cadena

```mermaid
flowchart LR
  C[RemoteUiPage<br/>renderer SDUI] -->|NDJSON| T[BT SPP / WS / TCP]
  T -->|ui.open / ui.event| CS[ControlSession]
  CS -->|IRemoteUiService| U[RemoteUiSessionService]
  U -->|IUiScreenDefinition| N[NmapUiScreen]
  U -->|IUiScreenDefinition| H[HomeUiScreen]
  U -->|IUiScreenDefinition| P[PlaceholderUiScreen]
  N -->|INmapCommandBuilder| B[Validador / comando]
  N -->|INmapRunService| R[NmapRunService]
  R -->|onLine| N
  U -->|ui.screen / ui.patch| CS
  CS --> T
  T --> C
```

## Estados

### Propiedad de la sesión

```mermaid
stateDiagram-v2
  [*] --> SinDueno
  SinDueno --> ConDueno: ui.open (primera conexión)
  ConDueno --> ConDueno: ui.open / ui.event
  ConDueno --> SinDueno: ui.close
  ConDueno --> SinDueno: desconexión
  ConDueno --> ConDueno: otro cliente -> error busy
```

El estado de las pantallas **no** se destruye al desconectar: se conserva 5
minutos o hasta que termine la operación en curso. Un `ui.open` posterior
devuelve la pantalla completa.

### Nmap

```mermaid
stateDiagram-v2
  [*] --> Configuring
  Configuring --> Configuring: change / next / back
  Configuring --> Configuring: next inválido (alert)
  Configuring --> Running: press scan.start
  Running --> Running: ui.patch (líneas)
  Running --> Finished: result ok
  Running --> Failed: result error
  Running --> Cancelled: press scan.cancel
  Finished --> Configuring: press scan.new
  Cancelled --> Configuring: press scan.new
  Failed --> Configuring: press scan.new
```

## Errores

| Falla | Código | UI |
|---|---|---|
| Pantalla inexistente (`ui.open`/`ui.navigate`) | `unknown_screen` | Alert + volver a Home. |
| `ui.navigate` sin `target` | `invalid_message` | Descartar el mensaje. |
| Evento/nodo inválido | `invalid_event` | Resync con `ui.open`. |
| Otro cliente tiene el control | `busy` | Banner "otro dispositivo tiene el control". |
| UI remota no disponible | `not_found` | Mensaje de servidor sin UI. |
| Comando Nmap inválido | `nmap_target_required`, … | `alert` dentro de la pantalla, no `error` de protocolo. |
| Fallo al ejecutar Nmap | `could_not_execute` / `busy` | Alert con el mensaje y botón de reintento. |
| Error inesperado | `unexpected` | Alert genérica, sin detalles crudos. |

Los errores de validación de campos viajan como nodos `alert` dentro de
`ui.screen`; el cliente no los trata como fallos de conexión.
