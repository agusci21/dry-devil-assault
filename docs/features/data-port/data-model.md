# Feature: puerto de datos USB — modelo de datos

## Estado persistido (sin Hive)

Esta feature **no usa Hive**. El estado vive en dos ficheros de arranque de la
Raspberry Pi:

| Fichero | Contenido relevante |
|---|---|
| `/boot/firmware/config.txt` | `dtoverlay=dwc2,dr_mode=<peripheral\|host\|otg>` |
| `/boot/firmware/cmdline.txt` | `modules-load=dwc2,g_ether`, `g_ether.dev_addr=02:dd:dd:dd:dd:01`, `g_ether.host_addr=02:dd:dd:dd:dd:02` |

`cmdline.txt` debe quedar en **una sola línea**. Los tokens de `g_ether` solo
existen en modo gadget.

## Modo configurado vs. modo en ejecución

| Modo configurado | `config.txt` | `cmdline.txt` | `running` esperado |
|---|---|---|---|
| `gadget` | `dr_mode=peripheral` | con `modules-load=dwc2,g_ether` y MACs | `gadget` |
| `host` | `dr_mode=host` | sin tokens de `g_ether` | `host` |
| `otg` | `dr_mode=otg` | según configuración previa | `otg`/`unknown` |
| `unknown` | sin `dtoverlay=dwc2` legible | — | `unknown` |

`running` se lee de `/proc/device-tree/soc/usb@*/dr_mode`. Si el modo
configurado y el de ejecución son conocidos y difieren, hay reinicio pendiente.

## Transiciones

```mermaid
stateDiagram-v2
    [*] --> Gadget: gadget
    [*] --> Host: host
    Gadget --> Host: host + reinicio
    Host --> Gadget: gadget + reinicio
    Gadget --> Gadget: idempotente (sin reinicio si running=gadget)
    Host --> Host: idempotente (sin reinicio si running=host)
```

- **gadget → host**: se reescribe `dtoverlay` a `dr_mode=host` y se retiran
  `modules-load=dwc2,g_ether`, `g_ether.dev_addr` y `g_ether.host_addr` de
  `cmdline.txt`.
- **host → gadget**: se reescribe `dtoverlay` a `dr_mode=peripheral` y se
  agregan los tres tokens de `g_ether` sin duplicarlos.
- **Backup**: antes de la primera escritura se crea `config.txt.bak` y
  `cmdline.txt.bak`; un backup existente no se sobrescribe.
- **Reinicio**: el script no reinicia nunca. Devuelve `reboot_required=true`
  para que la UI, la API o el operador lo decidan.

## JSON de `status`

```json
{
  "installed": true,
  "supported": true,
  "mode": "gadget",
  "running": "host",
  "reboot_required": true,
  "detail": "model=Raspberry Pi Zero 2 W Rev 1.0 udc_present=1"
}
```

- `mode`: `gadget` \| `host` \| `otg` \| `unknown`.
- `running`: `gadget` \| `host` \| `otg` \| `unknown`.
- `reboot_required`: solo es `true` si ambos modos son conocidos y difieren.
- `detail`: modelo detectado y presencia de UDC (sin secretos).

## JSON de aplicación

```json
{"ok":true,"action":"host","mode":"host","running":"gadget","reboot_required":true}
```

Equipo no soportado:

```json
{"ok":false,"error":"unsupported"}
```

La operación `field.data_port` expone `{mode, reboot_required}` sobre este mismo
estado. El detalle de uso está en [`overview.md`](overview.md).
