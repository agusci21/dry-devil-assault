# Kiosco: panel de funciones y scripts de campo

## Objetivo

Una Pi nueva debe poder habilitar sus funciones desde la pantalla táctil, con
botones grandes, sin SSH ni comandos. Cada botón llama a un script idempotente
`on|off|status`; la UI no ejecuta `systemctl` ni `bluetoothctl` directamente.

## Panel “Funciones de campo”

Está implementado en **Ajustes → Control remoto** como `FieldControlSection`
(widgets `Dd*`, objetivo táctil mínimo 48 lpx). Muestra el estado real de cada
script y deshabilita las acciones mientras hay una operación en curso:

| Sección | Botón | Estado visible | Acción |
|---|---|---|---|
| Bluetooth | Encender / Apagar | `Powered`, `Pairable`, `Discoverable` | `dry-devil-bluetooth` |
| Terminal | Habilitar / Deshabilitar | `active`, `enabled`, canal 1 | `dry-devil-terminal` |
| Control remoto | Habilitar / Deshabilitar | `127.0.0.1:8765`, proceso | `dry-devil-control` |
| Pareo | Modo pareo (120 s) | cuenta regresiva, `Discoverable`, agente | `dry-devil-pairing` |
| Pantalla | Encender / apagar el panel | target activo (`graphical`), timer habilitado, estado del panel | `dry-devil-display`, `dry-devil-screen` |
| Sistema | Apagar / Reiniciar | confirmación | `dry-devil-poweroff` |

El **Puerto único USB** no está dentro de este panel: tiene su propio apartado
**Ajustes → Puerto único USB** (`UsbPortSection`). Se muestra si el script
informa `supported=true` (modelo Raspberry Pi Zero, Zero W o Zero 2 W). La UDC
se informa como detalle, pero no se exige: en modo host puede no estar
registrada. En cualquier otro equipo el apartado explica que no aplica.

El panel incluye además **“Preparar para campo”** (`dry-devil-field prepare`),
que ejecuta en orden kiosco, Bluetooth, terminal y control, y activa la API por
WiFi con token. Es el botón de primera vez para una Pi nueva. El arranque
automático de Pi usa el mismo `prepare` desde `dry-devil-firstboot`.

La UI debe:

- mostrar el estado real (no solo el último clic),
- deshabilitar el botón mientras la operación está en curso,
- mostrar errores normalizados y el `journalctl` resumido,
- pedir confirmación para apagar/reiniciar,
- no permitir dos operaciones simultáneas sobre el mismo servicio.

## Contratos de los scripts

Convenciones comunes:

```text
dry-devil-<función> {on|off|status} [--json] [--seconds=N]
```

- Idempotentes: `on` dos veces no falla; `off` dos veces no falla.
- `status` devuelve 0 si la función está disponible y un JSON estable con
  `{"enabled":bool,"active":bool,"detail":...}`.
- Códigos: `0` ok, `2` uso inválido, `3` no disponible (falta binario/unidad),
  `4` permiso.
- Mensajes con prefijo `dry-devil-field` (journal de la unit cuando los invoca
  systemd); sin secretos.
- Nunca borran el timer ni lo deshabilitan como efecto colateral; el único
  opt-out explícito es `dry-devil-kiosk off` (y `on` lo restaura).

### `dry-devil-bluetooth`

| Acción | Efecto |
|---|---|
| `on` | `bluetoothctl power on`; `pairable on`. **No** enciende `discoverable`. |
| `off` | `bluetoothctl power off` (corta el enlace; el daemon queda esperando). |
| `status` | `bluetoothctl show`, `sdptool browse local`, equipos pareados. |

### `dry-devil-terminal`

Gestiona `dry-devil-btshell.service` (RFCOMM + pty + puente de control).

| Acción | Efecto |
|---|---|
| `on` | `systemctl enable --now dry-devil-btshell`; verifica canal 1 y SPP. |
| `off` | `systemctl disable --now dry-devil-btshell`. |
| `status` | `active/enabled`, última línea del journal, canal SDP. |

La unit debe mantener `Requires=bluetooth.service`,
`ConditionPathExists=/sys/class/bluetooth/hci0`, `power on` + `sdptool add SP` en
`ExecStartPre` y `Restart=on-failure`.

### `dry-devil-control`

Gestiona `dry-devil-control.service` (servidor NDJSON headless en
`127.0.0.1:8765`).

| Acción | Efecto |
|---|---|
| `on` | `systemctl enable --now dry-devil-control`; espera el puerto. |
| `off` | `systemctl disable --now dry-devil-control`. |
| `status` | proceso, `ss -ltn` en 8765, versión/catálogo si responde. |

Nota: el modo control de `btshell` **requiere** este servicio. Si está apagado,
las conexiones `0x01` se cierran y solo queda la terminal TTY. Para el celular
hacen falta **terminal + control**: `dry-devil-terminal` es el transporte RFCOMM
y `dry-devil-control` el servidor. “Preparar para campo” enciende ambos.

### `dry-devil-data-port`

Selecciona el rol del **único puerto USB de datos** de la Pi Zero/Zero 2 W.
Cambia el arranque; **no se aplica en caliente** y el script nunca reinicia.

| Acción | Efecto |
|---|---|
| `gadget` | `config.txt`: `dtoverlay=dwc2,dr_mode=peripheral`; `cmdline.txt`: `modules-load=dwc2,g_ether` + MACs `g_ether.*`. |
| `host` | `config.txt`: `dtoverlay=dwc2,dr_mode=host`; `cmdline.txt`: quita `modules-load=dwc2,g_ether` y `g_ether.*`. |
| `status` | `supported`, `mode`, `running`, `reboot_required`; `--json` estable. |

- Detección en shell: modelo `Raspberry Pi Zero` en `/proc/device-tree/model`.
  La UDC de `/sys/class/udc` se informa en `detail` pero no se exige (en modo
  host puede faltar). Sin el modelo, `supported=false` y las acciones salen con
  código `3`.
- Crea `config.txt.bak`/`cmdline.txt.bak` una sola vez, deja `cmdline.txt` en
  una línea y no duplica tokens.
- Si el modo configurado difiere del de ejecución, informa
  `reboot_required=true`; el operador reinicia desde Ajustes o con
  `dry-devil-poweroff reboot`.
- En **Ajustes → Puerto único USB** aparece como botones Gadget/Host solo con
  `supported=true`. Detalle:
  [`../data-port/overview.md`](../data-port/overview.md).

### `dry-devil-pairing`

Ventana de pareo bajo demanda; no deja un agente permanente.

| Acción | Efecto |
|---|---|
| `on [--seconds=120]` | `power on`, `pairable on`, `discoverable on`, inicia el agente root `NoInputNoOutput`, aplica `trust` al equipo que paree y programa el cierre. |
| `off` | Detiene el agente, `discoverable off`, `pairable off`. |
| `status` | segundos restantes, `Discoverable`, agente activo, último equipo pareado. |

Reglas:

- El agente corre como root (política D-Bus de BlueZ).
- `discoverable` y `pairable` solo durante la ventana.
- El pareo persiste en `/var/lib/bluetooth`; no hace falta repetir la ventana
  para el mismo celular.
- Si el agente no está disponible, el botón muestra el error y no deja
  `discoverable` encendido.

### `dry-devil-display`

Gestiona el escritorio **sin tocar el timer**.

| Acción | Efecto |
|---|---|
| `on` | Asegura `graphical.target` (idempotente) y enciende el panel. |
| `off` | Solo apaga la pantalla (`dry-devil-screen off`); **no** cambia el target. |
| `status` | target activo, `display-autostart.timer` enabled/active, estado del panel. |

`dry-devil-display` nunca deshabilita el timer ni cambia el default. `off` no
vuelve a TTY: X, lightdm y el kiosco siguen activos con el panel apagado.

### `dry-devil-screen`

Controla **solo el panel**, sin tocar systemd ni el target.

| Acción | Efecto |
|---|---|
| `on` | Enciende el panel (`xset`/DPMS; fallback `/sys/class/graphics/fb*/blank`). |
| `off` | Apaga el panel (blank/DPMS). |
| `status` | Estado actual del panel (`--json` disponible). |

El LCD SPI no expone control de retroiluminación por software: “apagar” deja el
framebuffer en negro y la retroiluminación puede seguir encendida. Un toque lo
vuelve a encender.

### `dry-devil-poweroff`

| Acción | Efecto |
|---|---|
| `poweroff` | Confirmación en la UI; `systemctl poweroff`. |
| `reboot` | Confirmación; `systemctl reboot`. |

Debe sincronizar/cerrar antes de apagar y registrarse en el journal. Es la vía
segura antes de desenchufar la batería.

### `dry-devil-kiosk` (existente)

`on|off|status`: crea/borra `/etc/dry_devil/kiosk` y habilita/deshabilita
`dry_devil.service` + `display-autostart.timer`. **No** elimina el timer. `off`
desactiva app y screensaver, pero **no** cambia `graphical.target` ni apaga el
panel: el escritorio sigue activo.

## Seguridad y privilegios

- El kiosco corre como root (ADR 0003); si se ejecuta como `faci`, usar una lista
  cerrada de sudoers NOPASSWD:
  ```sudoers
  faci ALL=(root) NOPASSWD: /usr/local/sbin/dry-devil-bluetooth
  faci ALL=(root) NOPASSWD: /usr/local/sbin/dry-devil-terminal
  faci ALL=(root) NOPASSWD: /usr/local/sbin/dry-devil-control
  faci ALL=(root) NOPASSWD: /usr/local/sbin/dry-devil-data-port
  faci ALL=(root) NOPASSWD: /usr/local/sbin/dry-devil-pairing
  faci ALL=(root) NOPASSWD: /usr/local/sbin/dry-devil-display
  faci ALL=(root) NOPASSWD: /usr/local/sbin/dry-devil-poweroff
  ```
  Sin comodines ni `sh -c`.
- No exponer una shell genérica en el panel ni en el canal de control.
- El agente de pareo solo existe durante la ventana; al cerrar, se detiene.
- El botón de apagado pide confirmación y no se puede disparar por accidente.

## Empaquetado

El `.deb` ya incluye todo lo necesario para una instalación limpia:

- `usr/local/sbin/dry-devil-btshell` (desde `scripts/bt/btshell.py`).
- `lib/systemd/system/dry-devil-btshell.service`.
- `lib/systemd/system/bluetooth.service.d/compat.conf` (`bluetoothd --compat`
  para `sdptool add SP` en BlueZ ≥ 5.66).
- `usr/local/sbin/dry-devil-pairing` + `dry-devil-btagent` (agente D-Bus root).
- `usr/local/sbin/dry-devil-{bluetooth,terminal,control,data-port,display,screen,poweroff,field,kiosk}`.
- `lib/systemd/system/dry-devil-firstboot.service`.
- Conffiles `/etc/default/dry-devil` y `/etc/default/dry-devil-btshell`.
- `postinst` que habilita `dry-devil-control`, `dry-devil-btshell` y
  `dry-devil-firstboot` (sin tocar el timer de pantalla).
- `Depends: python3, python3-dbus, python3-gi, bluez`; `nmap` queda en
  `Suggests`/instalación por la ruta rápida.

`scripts/bt/install.sh` queda **solo para desarrollo**; no es necesario en una
Pi de campo. Detalle del bootstrap en
[`remote-bootstrap.md`](remote-bootstrap.md).

## Criterios de aceptación

- [ ] Pi limpia + `.deb` + batería: los servicios de control y terminal quedan
      activos sin comandos.
- [ ] Panel de funciones visible en el kiosco; cada botón refleja el estado real.
- [ ] “Preparar para campo” deja Bluetooth + terminal + control listos.
- [ ] “Modo pareo” permite parear un celular nuevo y se apaga solo.
- [ ] “Pantalla” enciende/apaga el panel sin cambiar el target ni eliminar el
      timer.
- [ ] “Apagar” permite desenchufar la batería sin corromper la SD.
- [ ] Todos los scripts son idempotentes y tienen tests con fakes de
      `systemctl`/`bluetoothctl`.

## Referencias

- [`overview.md`](overview.md) — decisiones y roadmap.
- [`flow.md`](flow.md) — diagramas.
- [`errors-and-fixes.md`](errors-and-fixes.md) — errores y soluciones.
