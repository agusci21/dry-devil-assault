# Bootstrap de campo: de imagen limpia a equipo operativo

## Objetivo

Que una Raspberry Pi recién flasheada quede lista para auditoría **sin SSH y
sin teclado**:

1. instalar el `.deb`,
2. dejar que el primer arranque prepare Bluetooth, terminal, control y token,
3. parear el celular durante una ventana acotada,
4. operar por Bluetooth (terminal/catálogo) o por WiFi (API con token).

El bootstrap **no** activa el kiosco fuera de la Pi ni elimina el
`display-autostart.timer`: `graphical.target` es el default y el timer solo
gestiona el apagado del panel por inactividad.

## Flujo

```mermaid
flowchart TD
    A["Imagen limpia de Raspberry Pi OS 64-bit"] --> B["Instalar el .deb\ndpkg -i / apt install"]
    B --> C["postinst habilita\ncontrol + btshell + firstboot"]
    C --> D{"¿Raspberry Pi?\n/proc/device-tree/model"}
    D -- "No (portátil/x86)" --> E["Solo app instalada\ndaemon no se prepara"]
    D -- "Sí" --> F["dry-devil-firstboot.service\noneshot, antes de control"]
    F --> G{"¿field-configured?"}
    G -- "Ya existe" --> H["No hace nada"]
    G -- "No existe" --> I{"DRY_DEVIL_AUTOPROVISION=0"}
    I -- "Sí" --> J["Opt-out: no prepara\nni marca"]
    I -- "No" --> K["dry-devil-field prepare"]
    K --> L["kiosk on\nbluetooth on\nterminal on\ncontrol on"]
    L --> M["dry_devil_provision --enable-remote\nHive root + token CSPRNG"]
    M --> N["pairing 300 s\npower/pairable/discoverable\nagente root NoInputNoOutput"]
    N --> O["marcador\n/etc/dry-devil/field-configured 0600"]
    O --> P["dry-devil-control.service\n:8765 + HTTP/HTTPS 8766/8767"]
    O --> Q["dry-devil-btshell.service\nRFCOMM canal 1"]
    P --> R["Celular: QR con IP real\nhttp(s)://IP:8766|8767"]
    Q --> S["Celular: parear y operar\nterminal o catálogo 0x01"]
    R --> T["Escritorio siempre\n(kiosco si está habilitado)"]
    S --> T
```

## Piezas que instala el `.deb`

| Archivo / unidad | Función |
|---|---|
| `/usr/local/sbin/dry-devil-btshell` | daemon RFCOMM + pty + puente de control (desde `scripts/bt/btshell.py`) |
| `/lib/systemd/system/dry-devil-btshell.service` | terminal Bluetooth, canal 1 |
| `/lib/systemd/system/bluetooth.service.d/compat.conf` | `bluetoothd --compat` para `sdptool add SP` en BlueZ ≥ 5.66 |
| `/usr/local/sbin/dry-devil-{bluetooth,terminal,control,pairing,display,poweroff}` | scripts de campo idempotentes |
| `/usr/local/sbin/dry-devil-field` | `prepare`, `firstboot`, `status` |
| `/usr/local/sbin/dry-devil-btagent` | agente D-Bus root `NoInputNoOutput` de la ventana de pareo |
| `/usr/local/sbin/dry-devil-kiosk` | opt-in/opt-out del kiosco; nunca borra el timer |
| `/lib/systemd/system/dry-devil-control.service` | daemon headless `:8765` + API por WiFi si está activa |
| `/lib/systemd/system/dry-devil-firstboot.service` | autoprovisión de primer arranque |
| `/etc/default/dry-devil` | conffile: `DRY_DEVIL_AUTOPROVISION`, `DRY_DEVIL_PAIRING_SECONDS` |
| `/etc/default/dry-devil-btshell` | conffile: `BTSHELL_USER`, `BTSHELL_CHANNEL` |
| `/opt/dry_devil/dry_devil_provision` | CLI headless de la API por WiFi |

Dependencias declaradas:

```text
Depends: libgtk-3-0, liblzma5, python3, python3-dbus, python3-gi, bluez
Recommends: hostapd, dnsmasq, network-manager, iw
```

`python3-dbus`/`python3-gi` son necesarios para el agente de pareo y la
integración BlueZ. El `.deb` **no** declara `nmap` ni el stack de cracking como
dependencia dura.

## Contrato de los scripts

```text
dry-devil-<función> {on|off|status} [--json] [--seconds=N]
dry-devil-field    {prepare|firstboot|status|token} [--json]
```

`status --json` devuelve un objeto estable con al menos:

```json
{
  "installed": true,
  "enabled": true,
  "active": true,
  "detail": "texto legible",
  "...": "campos específicos del script"
}
```

Campos adicionales por script:

| Script | Campos propios |
|---|---|
| `dry-devil-bluetooth` | `powered`, `pairable` |
| `dry-devil-terminal` | `unit` |
| `dry-devil-control` | `unit` |
| `dry-devil-pairing` | `remaining`, `discoverable`, `pairable`, `agent` |
| `dry-devil-display` | `target`, `timer_enabled`, `timer_active` |
| `dry-devil-kiosk` | `detail` con marcador, app y timer |
| `dry-devil-field status` | objetos `kiosk`, `bluetooth`, `terminal`, `control`, `pairing`, `display` |

Códigos de salida:

| Código | Significado |
|---|---|
| `0` | operación correcta |
| `2` | uso inválido |
| `3` | función no disponible (falta binario, unit o dependencia) |
| `4` | permiso insuficiente |

Reglas comunes:

- son **idempotentes**: `on`/`off` repetidos no fallan;
- no escriben secretos en logs ni en la salida;
- imprimen mensajes con prefijo `dry-devil-field`; cuando los invoca systemd,
  esos mensajes quedan en el journal de la unit correspondiente;
- **nunca** tocan `display-autostart.timer` ni el target por defecto como efecto
  colateral; el único opt-out es `dry-devil-kiosk off` (app + screensaver, no el
  target).

## Arranque y orden systemd

```text
dry-devil-firstboot.service   ConditionPathExists=/proc/device-tree/model
                              ConditionPathExists=!/etc/dry-devil/field-configured
                              After=local-fs.target bluetooth.service
                              Before=dry-devil-control.service dry_devil.service
                              Type=oneshot, TimeoutStartSec=120
                              WantedBy=multi-user.target

dry-devil-control.service     Type=simple, WantedBy=multi-user.target
                              /opt/dry_devil/dry_devil_control --port 8765

dry-devil-btshell.service     Requires=bluetooth.service
                              ConditionPathExists=/sys/class/bluetooth/hci0
                              WantedBy=multi-user.target
```

`firstboot` corre **antes** de `dry-devil-control` para que el daemon arranque
con la configuración de API/token ya escrita en Hive. `btshell` y `control` se
habilitan en el `postinst`; el kiosco queda apagado hasta un
`dry-devil-kiosk on` explícito (lo hace `prepare`).

### Hive compartido

- La app y el daemon usan el **mismo Hive de root**:
  `/root/.local/share/com.example.dry_devil`.
- `dry_devil_provision` escribe ahí directamente: activa `remoteApiEnabled`,
  puertos y token. No hay una segunda base ni una UI intermedia.
- El kiosco corre como root (ADR 0003), así que no duplica la configuración.

### Token

- Lo genera `TokenGenerator` con CSPRNG (32 bytes → base64url).
- `dry-devil-field prepare` llama
  `dry_devil_provision --enable-remote --data-dir /root/.local/share/com.example.dry_devil`
  **sin** imprimir el token.
- Para leerlo sin UI ni pantalla (detiene el daemon mientras lee la caja Hive y
  lo vuelve a arrancar):

  ```bash
  sudo /usr/local/sbin/dry-devil-field token
  # o, equivalente y de bajo nivel:
  sudo /opt/dry_devil/dry_devil_provision \
    --print-token \
    --data-dir /root/.local/share/com.example.dry_devil
  ```

  Sin `--enable-remote`/`--disable-remote`, `dry_devil_provision` es
  **read-only**: no cambia la configuración ni desactiva la API. Si ya existe un
  token válido lo imprime; no lo rota en cada ejecución.
- `scripts/raspberry-pi/setup_dry_devil.sh` imprime el token al final para que
  puedas cargarlo en el celular sin pantalla.

## Verificación en la Pi

```bash
# Unidades y orden
systemctl status dry-devil-firstboot.service
systemctl status dry-devil-control.service
systemctl status dry-devil-btshell.service
systemctl list-dependencies dry-devil-control.service | head

# Estado de campo completo
sudo dry-devil-field status --json | python3 -m json.tool
sudo dry-devil-pairing status --json

# Marcador y conffiles
ls -l /etc/dry-devil/field-configured
cat /etc/default/dry-devil
systemctl show -p ConditionResult dry-devil-firstboot.service

# API por WiFi (sin token en health)
curl -sS http://10.42.0.1:8766/v1/health
# con TLS autofirmado:
curl -k -sS https://10.42.0.1:8767/v1/health

# Catálogo autenticado
TOKEN=$(sudo /opt/dry_devil/dry_devil_provision --enable-remote \
  --data-dir /root/.local/share/com.example.dry_devil --print-token)
curl -sS http://10.42.0.1:8766/v1/control \
  -H "Authorization: Bearer $TOKEN" \
  -H 'Content-Type: application/x-ndjson' \
  --data-binary $'{"v":1,"id":"1","type":"catalog"}\n'

# Logs del bootstrap
journalctl -u dry-devil-firstboot -b --no-pager
journalctl -u dry-devil-control -b --no-pager
journalctl -u dry-devil-btshell -b --no-pager
```

La IP del QR/URL es la **IP real** del equipo: `ILocalAddressSource` prefiere
`10.42.0.1` (hotspot/USB) y, si no existe, la primera IPv4 no link-local. No se
hardcodea loopback en el QR.

## Opt-out y rollback

Opt-out de la autoprovisión (sin desinstalar):

```bash
sudo sed -i 's/^DRY_DEVIL_AUTOPROVISION=.*/DRY_DEVIL_AUTOPROVISION=0/' \
  /etc/default/dry-devil
sudo rm -f /etc/dry-devil/field-configured
sudo reboot
```

Con `DRY_DEVIL_AUTOPROVISION=0` el servicio corre pero no prepara ni crea el
marcador; si más adelante se vuelve a `1`, el siguiente arranque lo prepara.

Rollback de la preparación (deja la app instalada, sin servicios de campo):

```bash
sudo systemctl disable --now dry-devil-firstboot
sudo dry-devil-control off
sudo dry-devil-terminal off
sudo dry-devil-bluetooth off
sudo dry-devil-pairing off
sudo rm -f /etc/dry-devil/field-configured
```

`dry-devil-kiosk off` es el único opt-out válido del kiosco y del timer.

## Límites conocidos

- **Una radio WiFi**: si `wlan0` está asociada a una red de cliente no puede ser
  AP a la vez. El hotspot y la API comparten interfaz.
- **TLS autofirmado**: el certificado cifra, pero no autentica la Pi ante un
  MITM. El cliente debe aceptar el certificado o fijar la huella.
- **Un cliente Bluetooth a la vez**: el adaptador sostiene un enlace ACL y
  `btshell` atiende una sesión RFCOMM por vez.
- **Un cliente HTTP/WS a la vez**: el segundo recibe `409 busy`.
- **La Pi Zero 2 W no soporta OpenVAS local**; el bootstrap no lo instala.
- El gate global de tests/cobertura tiene **deuda previa**; este bootstrap no
  promete cobertura 100 % global.

## Troubleshooting

| Síntoma | Causa probable | Acción |
|---|---|---|
| El celular no ve la Pi | `discoverable` solo existe durante la ventana | `sudo dry-devil-pairing on --seconds=120`; revisar `systemctl status bluetooth` |
| El pareo no pide confirmación | agente root no arrancó (falta `python3-dbus`/política D-Bus) | `journalctl -u dry-devil-firstboot`; `ls -l /usr/local/sbin/dry-devil-btagent`; `sudo dry-devil-pairing off` |
| `firstboot` no hizo nada | no es Pi, ya existe marcador o `DRY_DEVIL_AUTOPROVISION=0` | `systemctl show -p ConditionResult dry-devil-firstboot`; `ls /etc/dry-devil/field-configured`; `cat /etc/default/dry-devil` |
| No hay token/QR | el provision no llegó a escribir Hive | `sudo dry-devil-field prepare`; volver a ejecutar `dry_devil_provision --enable-remote --print-token` |
| `EADDRINUSE` en 8766/8767 | antes la app intentaba bindear con el daemon ya escuchando | ya está resuelto: en la Pi la app **delega** en `dry-devil-control.service` (restart + probe TCP); en desktop bindea in-process |
| Error de lock de Hive | la app/kiosco mantiene la caja abierta | detener temporalmente `dry_devil.service` o ejecutar el provision con la app cerrada |
| `/v1/health` no responde | `remoteApiEnabled` apagado o listener en otro puerto | `dry_devil_provision --print-token`; `ss -ltnp \| grep -E '8766\|8767'`; `journalctl -u dry-devil-control` |
| El puerto 8766/8767 no abre tras cambiar Ajustes | la app debe reiniciar el daemon | la app hace `systemctl restart dry-devil-control` + probe; si no, reiniciar a mano |

## Referencias

- [`overview.md`](overview.md) — decisiones y roadmap.
- [`kiosk-functions.md`](kiosk-functions.md) — contrato detallado de cada script.
- [`../control-api/protocol.md`](../control-api/protocol.md) — API, token y QR.
- [`../../provisioning.md`](../../provisioning.md) — runbook de imagen limpia.
- [`../../deployment.md`](../../deployment.md) — build e instalación del `.deb`.
