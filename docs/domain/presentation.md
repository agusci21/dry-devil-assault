<!-- SPDX-License-Identifier: AGPL-3.0-or-later -->

# Presentación y UI opcional

Dry Devil es **una sola app**: el engine (daemon + dominio) y la presentación
Flutter. La presentación es la superficie principal para el operador, pero no
es la fuente de verdad ni un requisito de funcionamiento.

Contrato relacionado: [`AGENTS.md`](../../AGENTS.md) (Visión de producto) y
[`use-cases.md`](use-cases.md).

## 1. Flutter es presentación

- Flutter es el **único** consumidor de widgets y del design system `Dd*`.
- La cadena es `componente → cubit → caso de uso`. El componente no conoce
  servicios, procesos ni Hive.
- El estado que muestra el cubit es estado de presentación; el estado real
  (proceso vivo, historial, configuración persistida) vive en servicios y
  repositorios.
- Si la UI se cierra, desmonta o no existe, el engine sigue igual.

```mermaid
flowchart LR
  subgraph UI["presentation (Flutter)"]
    C[Componente Dd*] --> CU[Cubit]
  end
  CU -->|UseCase| D[application/domain]
  subgraph ENGINE["engine headless"]
    D --> S[services] --> R[repositories] --> I[integrations]
  end
  DAEMON[dry_devil_control] --> CAPI[control API NDJSON v1]
  CAPI --> D
```

## 2. Cómo se apaga la UI

Apagar la presentación es una decisión operativa, no un modo del producto:

| Acción | Efecto | El engine sigue |
|---|---|---|
| Detener la app gráfica / cerrar la sesión | No hay ventana ni kiosco | Sí, si `dry-devil-control.service` está activo |
| `dry-devil-display off` (servicio independiente) | Se libera el display (ahorro en Pi) | Sí, por la control API |
| Arrancar solo el daemon | No hay Flutter en memoria | Sí, con el 100 % de las capacidades del catálogo |
| Headless por inactividad (cuando se implemente) | Se detiene el escritorio | Sí; es un toggle, no un modo |

Reglas:

- Deshabilitar la UI **no cambia las capacidades**: si una función solo existe
  en el widget, es deuda remota, no una excepción.
- La pantalla apagada y el headless por inactividad son opciones distintas de
  la UI; no se agrupan en un botón.
- Ningún toggle de presentación debe cortar el control remoto.

## 3. Clientes del engine

Todos hablan el **mismo sobre**: NDJSON v1, una operación de control a la vez.
El protocolo está en
[`docs/features/control-api/protocol.md`](../features/control-api/protocol.md).

| Cliente | Transporte | Estado | Qué aporta |
|---|---|---|---|
| UI local Flutter | En proceso (casos de uso) | Implementado | Operación completa, touch-first en 480x320 |
| SDUI | `ui.open` / `ui.event` / `ui.close` sobre NDJSON | Parcial (pantallas reales: home, nmap, historial, handshake, bettercap, dos, compartir y ajustes; placeholders: vulnerabilidades, hashcat y auditoría de router) | Operar desde otro equipo sin reimplementar pantallas |
| Bluetooth SPP | SPP con primer byte `0x01` = JSON, `0x00` = shell/PTY | Implementado | Control desde celular/portátil sin red |
| HTTP/WS | `:8766` / `:8767` con token | Implementado | Integración por scripts y clientes web |
| TCP loopback | `127.0.0.1:8765` | Implementado | Puente del daemon y de BT |
| TUI de consola | NDJSON sobre TCP o stdio | **No implementado (deuda)** | Operar por SSH sin UI gráfica |

Un solo cliente de control a la vez: el segundo recibe `busy`. No hay shell
remoto en el protocolo; solo operaciones del catálogo.

## 4. Contrato de la TUI de consola

Nombre propuesto: `dry_devil_tui`. **No está implementado**; esta sección fija
el contrato para que la implementación no invente un segundo engine.

- Es un **cliente** del protocolo **`v:1`**: `hello`, `catalog`, `execute`,
  `cancel`, `ping` y el stream de eventos (`accepted`, `output`, `progress`,
  `result`, `error`, `pong`). Nada más.
- **Transportes previstos:** TCP loopback `127.0.0.1:8765` (uso local o por
  túnel SSH), HTTP/WS `:8766`/`:8767`, y stdin/stdout para uso local en la misma
  máquina cuando el operador la lanza junto al daemon. Bluetooth SPP no es un
  transporte propio de la TUI: si se usa, pasa por el framing de la §3.
- **Autenticación:** HTTP/WS con `Authorization: Bearer <token>` (el mismo del
  pareo/QR). TCP loopback sin token por ahora; es una **deuda de seguridad
  documentada** (loopback se asume confiable, pero el daemon corre como root y
  cualquier proceso local puede ejecutar operaciones). TLS es opt-in igual que
  en el resto de la control API.
- **Un cliente de control a la vez:** el segundo que intenta `execute` recibe
  `busy`; la TUI lo muestra y no reintenta en loop.
- **Framing Bluetooth:** si la TUI se conecta por SPP, el primer byte de modo es
  `0x01` (JSON NDJSON) — igual que cualquier cliente BT — y `0x00` queda
  reservado para shell/PTY.
- **Render:** la TUI **NO** renderiza `ui.screen` ni `ui.patch` en v2. Usa
  `catalog` + `execute` + eventos; si el daemon anuncia `capabilities:["ui"]` lo
  ignora y sigue por catálogo. Renderizar SDUI en consola queda fuera de
  alcance y no es requisito de paridad.
- No reimplementa validaciones, argv, parseo ni persistencia: si una acción no
  está en `catalog`, la TUI no la inventa.
- Paridad: cualquier operación del catálogo es alcanzable desde la TUI con los
  mismos argumentos; las que falten en el catálogo son deuda del catálogo, no
  de la TUI.
- Entrada: teclado (flechas/`j`/`k`, `Enter`, `Esc`, `q`) y navegación por
  menús; sin necesidad de mouse.
- Salida: pensada para **80x24** y para SSH con TERM estándar; sin ANSI
  obligatorio, sin gráficos, con paginación explícita de resultados largos.
- Streaming: la salida de una operación se imprime a medida que llega y se
  puede cancelar con `cancel` sobre el `id` en curso.
- Configuración por flags o variables (`--host`, `--port`, token); nunca
  hardcodea el equipo.

Hasta que exista, la operación sin UI se hace con un cliente NDJSON genérico
(`nc`/`socat`) contra `127.0.0.1:8765` o por HTTP/WS, y esa carencia se lista
como deuda en [`use-cases.md`](use-cases.md) §5 (feature `control_api`).

## 5. Reglas de presentation

| Regla | Detalle |
|---|---|
| Prohibido `Process` y `dart:io` de proceso | La UI no lanza binarios ni abre sockets de proceso; eso vive en `services`/`integrations`. |
| Prohibido duplicar validaciones | Si una regla ya vive en un caso de uso, el widget solo refleja el `AppError`; no vuelve a decidir rangos ni formatos. |
| La UI no decide permisos ni scope | El alcance autorizado, el modo monitor o el root se resuelven en dominio/servicios; la UI muestra el estado y las advertencias. |
| La UI no es fuente de verdad | Un dato que no está en un servicio/repositorio se pierde al desmontar la vista y no es confiable. |
| Sin acciones exclusivas de la UI | Toda acción nueva se expone en el catálogo de control en el mismo paso o queda como deuda documentada. |
| Sin modos | Apagar UI, pantalla o escritorio son toggles independientes; no existe "modo consola" ni build distinta. |

## 6. Estado real de la paridad remota

Catálogo de operaciones (`execute`) verificado en
`lib/modules/control_api/services/operations/operation_registry.dart`:
`nmap.scan`, `system.ping`, `field.data_port`,
`dos.{capabilities,start,stop,history}` y las 12 acciones de `sharing`
(`sharing.{export,import,incoming,bundles,results}` y
`sharing.peers.{list,add,remove,ping,bundles,send,fetch}`). Pantallas verificadas
en `UiScreenRegistry`: `home`, `nmap`, `history`, `handshake`, `bettercap`,
`dos`, `sharing` y `settings` son reales; `vulnerabilities`, `hashcat` y
`router_audit` son `PlaceholderUiScreen`.

Estados: **sí** = operación presente en el catálogo; **parcial** = solo algunas
acciones; **no** = sin operación. En pantalla: **real**, **placeholder** o
**—** (no hay pantalla SDUI).

| ID deuda | Feature / módulo | Catálogo | Acciones | Pantalla SDUI | Deuda |
|---|---|---|---|---|---|
| **P1** | `nmap` | parcial | `nmap.scan` | real (`nmap`) | Faltan `nmap.cancel` y el historial como acciones |
| **P2** | `dos` | sí | `dos.capabilities`, `dos.start`, `dos.stop`, `dos.history` | real (`dos`) | Amplificación sin backend; paridad L4/L7/recursos/inalámbrico v1 completa |
| **P3** | `field` | parcial | `field.data_port` | — (se opera desde `settings`) | Faltan display, control, terminal, pareo y apagado |
| **P4** | `system` | parcial | `system.ping` | real (`home`, resumen del sistema) | Falta una operación de resumen del sistema |
| **P5** | `history` | no | — | real (`history`) | Sin operaciones `execute` para listar/ver el historial |
| **P6** | `handshake` | no | — | real (`handshake`) | Sin operaciones `execute`: capturar por remoto exige SDUI |
| **P7** | `bettercap` | no | — | real (`bettercap`) | Sin operaciones `execute` |
| **P8** | `settings` | no | — | real (`settings`) | Sin `execute` para leer/guardar ajustes; el puerto de datos viaja como `field.data_port` |
| **P9** | `home` | no | — | real (`home`) | Resumen del sistema solo por SDUI |
| **P10** | `vulnerabilities` | no | — | placeholder | Sin catálogo ni pantalla real |
| **P11** | `hashcat` | no | — | placeholder | Sin catálogo ni pantalla real |
| **P12** | `router_audit` | no | — | placeholder | Sin catálogo ni pantalla real |
| **P13** | `software` | no | — | — | Sin catálogo ni pantalla |
| **P14** | `wifi_hotspot` | no | — | — | Sin catálogo |
| **P15** | `openvas` | no | — | — | Sin catálogo |
| **P16** | `power` | no | — | — | Sin catálogo |
| **P17** | `remote_control` | no | — | — | Sin catálogo |
| **P18** | `control_api` | no | — | — | No se puede habilitar/rotar token por remoto |
| **P19** | `debug_http` | no | — | — | Sin catálogo |
| **P20** | `remote_ui` | no aplica | — (es el transporte `ui.*`) | es el transporte | Falta cobertura de más módulos y operaciones equivalentes |
| **P21** | `sharing` | sí | `sharing.export`, `sharing.import`, `sharing.incoming`, `sharing.bundles`, `sharing.results`, `sharing.peers.{list,add,remove,ping,bundles,send,fetch}` | real (`sharing`) | Token de peer en Hive plano 0600 + redacción; pinning TLS; el carril de artefactos por BT ocupa la sesión y el peer-to-peer automático por BT no está implementado (`sharing_bluetooth_client_unavailable`, usar HTTP/WS); `hashcat` sigue como placeholder (P11) |
| **P22** | `handshake` (actividad de red) | no | — | real (`handshake`) | Las fechas por red (última captura con hash, crackeada y sin éxito) solo se muestran en la UI local; la pantalla SDUI no las expone en esta entrega |
| **P23** | `trusted_devices` | sí | `trusted_devices.{status,events,pair.start,pair.refresh,pair.confirm,pair.reject,pair.cancel,device.unpair,device.ping,bluetooth.list,provision.request,provision.apply,provision.pending,provision.confirm,provision.reject}` | real (`trusted_devices`) | Pareo, ping, revocación, listado BT y aprovisionamiento WiFi/BT cifrado (X25519 + HKDF + AES-256-GCM) por UI local, catálogo y SDUI. La PSK no se persiste ni se devuelve al aplicar. NFC queda fuera de alcance. |
| **P24** | `trusted_devices` (desvinculación) | parcial | `trusted_devices.device.unpair` | real | El unpair local borra y publica `unpaired`, y avisa al peer de forma best-effort; si el peer no tiene el `device_id`, cambió de identidad, el nonce/reloj no coincide o el canal BT no está listo, el aviso falla y el peer no reacciona. Faltan cola/reintento del aviso y confirmación visible en el par; el modal de solicitud entrante ya está cubierto. |
| **P25** | `trusted_devices` (cliente) | parcial | — (bloqueado para rol `client`) | — (bloqueada para rol `client`) | El cliente companion se vincula por WiFi (`:8768`) y usa un handshake Ed25519 en todo canal de control. Para `role=client` el módulo y la pantalla `trusted_devices` se omiten del hello/catalog, `execute`/`ui.open`/`ui.navigate`/`ui.event` responden `control_forbidden`, se descartan los `ui.screen`/`ui.patch` de esa pantalla y se filtra el `nav`/cuerpo de `home`. Queda deuda: pareo por Bluetooth desde el cliente (RFCOMM canal 2; Android solo abre el SPP UUID del canal 1), gate criptográfico del canal TTY de `btshell.py` (byte `0x00`) y push de solicitudes de pareo en SDUI (hoy requiere abrir la pantalla o tocar Actualizar). |
| **—** | `shell` | no | — | — | Navegación local; no requiere operación |

Los IDs `P1`–`P23` (paridad) son estables y no deben confundirse con los IDs
`D*` de [`technical-debt/compilation.md`](../technical-debt/compilation.md): se
citan en el reporte de la tarea y en los planes de cada feature. Una deuda nueva
recibe el siguiente ID libre; no se reutiliza ni se borra la fila sin cerrar la
operación equivalente.

**Mapeo catálogo ↔ pantalla.** El id del catálogo es el módulo de la operación,
no el id de pantalla. `field.data_port` se opera desde la pantalla `settings` y
`field` **no** es una pantalla; `system.ping` se opera desde `home`. Un id de
módulo sin pantalla (`software`, `power`, …) no habilita una pantalla SDUI por
sí solo.

Conclusión: hoy «solo daemon» cubre Nmap, DoS, el puerto de datos y el ping.
El resto es deuda de paridad (R7) con ID en la tabla de arriba, y bloquea el
cierre de la deuda de compilación (ver
[`docs/technical-debt/compilation.md`](../technical-debt/compilation.md) D6).
Cada deuda se cierra en el mismo paso que su `IControlOperation`
([`use-cases.md`](use-cases.md) §10).
