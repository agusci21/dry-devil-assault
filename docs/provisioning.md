# Aprovisionamiento desde cero (copia de seguridad de la Pi)

Runbook para reconstruir el dispositivo completo desde una imagen limpia de
Raspberry Pi OS. Si se formatea la tarjeta, seguí estas secciones en orden y
verificá al final con la checklist.

El **estado de referencia** (versiones y ficheros exactos) está al final, en
[§8](#8-estado-de-referencia).

## 0. Dispositivo de referencia

| Dato | Valor |
|---|---|
| Modelo | Raspberry Pi Zero 2 W (512 MB) |
| SO | Raspberry Pi OS 64-bit (Debian 13 trixie) |
| Kernel | `6.18.50+rpt-rpi-v8` |
| Hostname / usuario | `faci-pi-zero` / `faci` |
| Pantalla | LCD SPI 3.5" Waveshare (`waveshare35a`, ILI9486 + táctil ADS7846) |
| Wi-Fi | `192.168.54.119`, mDNS `faci-pi-zero.local` |
| USB gadget | `10.42.0.1/24` (host: `10.42.0.2/24`, alias `faci-pi-zero-usb`) |
| Arranque | `graphical.target` (escritorio siempre); el panel se apaga por inactividad |

## 1. Imagen y primer arranque

1. Raspberry Pi Imager → **Raspberry Pi OS (64-bit)**.
2. En las opciones de personalización: hostname `faci-pi-zero`, usuario `faci`,
   SSH activado (clave pública), Wi-Fi del operador.
3. Arrancar y entrar:

   ```bash
   ssh faci@faci-pi-zero.local
   sudo apt-get update && sudo apt-get full-upgrade -y
   ```

## 2. Configuración de arranque

Dos ficheros en `/boot/firmware/`. **Backup antes de tocar nada**:

```bash
sudo cp /boot/firmware/config.txt /boot/firmware/config.txt.bak
sudo cp /boot/firmware/cmdline.txt /boot/firmware/cmdline.txt.bak
```

### 2.1 `config.txt`

Mantener del sistema base: `dtparam=spi=on`, `dtparam=i2c_arm=on`,
`dtparam=audio=on`, `enable_uart=1`. Añadir (idempotente):

```bash
add_cfg() {
  grep -qxF -- "$1" /boot/firmware/config.txt || \
    echo "$1" | sudo tee -a /boot/firmware/config.txt >/dev/null
}
add_cfg 'dtoverlay=waveshare35a:rotate=90'          # LCD SPI 3.5"
add_cfg 'dtoverlay=dwc2,dr_mode=peripheral'         # puerto USB en modo gadget
```

Si el panel no está montado, **comentá** `dtoverlay=waveshare35a`; el sistema
queda sin LCD ni dispositivos fantasma (`fb1`, táctil), con el escritorio activo.

### 2.2 `cmdline.txt`

Debe quedar **una sola línea**. Añadir tokens sin duplicar:

```bash
CMDLINE=/boot/firmware/cmdline.txt
sudo sed -i '2,$d' "$CMDLINE"          # descarta líneas extra de ediciones previas
add_tok() {
  grep -qF -- "$1" "$CMDLINE" || sudo sed -i "1 s|\$| $1|" "$CMDLINE"
}
add_tok 'modules-load=dwc2,g_ether'
add_tok 'fbcon=map:10'
add_tok 'fbcon=font:ProFont6x11'
add_tok 'g_ether.dev_addr=02:dd:dd:dd:dd:01'
add_tok 'g_ether.host_addr=02:dd:dd:dd:dd:02'
```

- `modules-load` habilita el gadget USB al arranque.
- `g_ether.*` fija las MACs (sin esto el host renombra la interfaz en cada boot).
- `fbcon=map:10` manda la consola al panel SPI.

> El `PARTUUID` de `root=` lo pone la imagen: no lo copies a mano.

## 3. Base del sistema

```bash
sudo apt-get install -y nmap aircrack-ng iw hashcat pocl-opencl-icd
sudo apt-get install -y hcxtools hcxdumptool          # opcional (handshake)
sudo apt-get install -y bettercap                     # opcional
```

> El script de §4.1 hace esto con `--with-tools` (por defecto en la Pi). El
> `.deb` ya **no** los declara como `Depends`, así que instalarlo en un portátil
> no arrastra hashcat/PoCL.

Ajuste para el arranque gráfico sin KMS (ver §6.5):

```bash
sudo sed -i 's/^#DefaultDeviceTimeoutSec=90s/DefaultDeviceTimeoutSec=10s/' \
  /etc/systemd/system.conf
sudo systemctl daemon-reexec
```

## 4. Instalar Dry Devil

### 4.1 Ruta rápida (script idempotente)

`scripts/raspberry-pi/setup_dry_devil.sh` aplica §2, §3, §4 y §6 de una vez, sin
duplicar líneas si ya estaban:

```bash
# En el portátil
./scripts/buildx.sh
scp dist/dry_devil_*_arm64.deb scripts/raspberry-pi/setup_dry_devil.sh \
  faci@faci-pi-zero.local:/tmp/

# En la Pi (pide sudo una vez)
ssh -t faci@faci-pi-zero.local \
  'sudo bash /tmp/setup_dry_devil.sh /tmp/dry_devil_*_arm64.deb'
```

| Opción | Efecto |
|---|---|
| `--dry-run` | Muestra el plan sin tocar nada |
| `--no-lcd` | No activa `dtoverlay=waveshare35a` |
| `--no-usb-gadget` | No configura el gadget USB |
| `--no-tools` | No instala nmap/aircrack-ng/hashcat/… |

Detecta la plataforma: en una Raspberry Pi configura el kiosco; en **cualquier
otro equipo instala solo la app** (sin tocar systemd, arranque, red ni `/boot`).

```bash
# Portátil: solo la app
sudo ./scripts/raspberry-pi/setup_dry_devil.sh dist/dry_devil_*_amd64.deb
```

En la Raspberry Pi, al final del script se ejecuta
`/usr/local/sbin/dry-devil-field prepare`: activa el kiosco, Bluetooth, la
terminal, el control headless y la API por WiFi con token. El primer arranque
automático (firstboot) hace lo mismo aunque no uses este script; ver
[§6.2](#62-primer-arranque-automático). Después de la ruta rápida en la Pi:
`sudo reboot`.

### 4.2 Manual

Opción A (desde el portátil, recomendada):

```bash
./scripts/buildx.sh
RASPI_HOST=faci@faci-pi-zero.local ./scripts/copy_and_install_in_raspi.sh
```

Opción B (en la Pi, con el `.deb` copiado):

```bash
sudo apt-get install -y ./dry_devil_<version>_arm64.deb
```

El `.deb` instala:

| Ruta | Contenido |
|---|---|
| `/opt/dry_devil/` | binario + bundle Flutter |
| `/lib/systemd/system/dry_devil.service` | kiosco, `WantedBy=graphical.target` |
| `/lib/systemd/system/display-autostart.{service,timer}` | screensaver del panel: asegura `graphical.target` y apaga por inactividad |
| `/usr/local/sbin/display-autostart` | lógica de pantalla + bucle de screensaver |
| `/etc/default/display-autostart` | `CONFIRM_SECONDS`, `FORCE_DESKTOP`, `LCD_PRESENT_GPIO` |
| `/lib/systemd/system/dry-devil-control.service` | daemon headless `:8765` + API por WiFi |
| `/opt/dry_devil/dry_devil_control` | binario del daemon de control |
| `/opt/dry_devil/dry_devil_provision` | CLI headless para activar API/token |
| `/lib/systemd/system/dry-devil-btshell.service` | terminal Bluetooth (RFCOMM canal 1) |
| `/usr/local/sbin/dry-devil-btshell` | daemon `btshell.py` empaquetado |
| `/lib/systemd/system/bluetooth.service.d/compat.conf` | `bluetoothd --compat` para SPP |
| `/lib/systemd/system/dry-devil-firstboot.service` | autoprovisión del primer arranque |
| `/usr/local/sbin/dry-devil-{bluetooth,terminal,control,pairing,btagent,display,screen,poweroff,field,kiosk}` | scripts de campo idempotentes |
| `/usr/local/sbin/dry-devil-data-port` | selección gadget/host del único puerto USB de datos (Pi Zero), con `status --json` |
| `/etc/default/dry-devil` | conffile: `DRY_DEVIL_AUTOPROVISION`, `DRY_DEVIL_PAIRING_SECONDS` |
| `/etc/default/dry-devil-btshell` | conffile: `BTSHELL_USER`, `BTSHELL_CHANNEL` |
| `/etc/logrotate.d/dry_devil` | rotación de logs |
| `/usr/share/applications/dry_devil.desktop` | lanzador |

> `dry-devil-data-port` modifica `config.txt`/`cmdline.txt` y **requiere
> reinicio**: no se aplica en caliente. Se elige en **Ajustes → Puerto único
> USB** o con `sudo dry-devil-data-port gadget|host`. En equipos
> sin UDC informa `supported=false`. Detalle:
> [`features/data-port/overview.md`](features/data-port/overview.md).

**Instalar no activa el kiosco**, pero el `postinst` sí habilita tres unidades
de campo: `dry-devil-control`, `dry-devil-btshell` y `dry-devil-firstboot`. Las
dos unidades del kiosco llevan `ConditionPathExists=/etc/dry_devil/kiosk`; en
la Pi, `setup_dry_devil.sh` y `dry-devil-kiosk on` fijan `graphical.target` y
habilitan las unidades:

```bash
sudo dry-devil-kiosk on        # crea el marcador, fija graphical.target y habilita
sudo dry-devil-kiosk status    # comprobar
sudo dry-devil-kiosk off       # desactiva app/screensaver; el escritorio sigue
```

En una **Raspberry Pi**, `dry-devil-firstboot` ejecuta
`dry-devil-field prepare` en el primer arranque tras instalar el paquete. En un
portátil/x86 no hace nada porque el script solo actúa si detecta Raspberry Pi.
Detalle completo en
[`features/field-ready/remote-bootstrap.md`](features/field-ready/remote-bootstrap.md).

> El hash de versión **no** cubre `packaging/`; si cambiás unidades o scripts,
> redesplegá con `FORCE=1`.

## 5. Red de gestión

### 5.1 Wi-Fi

La de la imagen (NetworkManager + avahi). `ssh faci@faci-pi-zero.local`.

### 5.2 USB gadget

El enlace directo Pi ⇄ portátil/móvil está en
[`docs/usb-gadget.md`](usb-gadget.md): configuración del host, alias SSH
`faci-pi-zero-usb`, Android y troubleshooting. El arranque ya quedó en §2.

Comprobación rápida en el portátil:

```bash
lsusb | grep 2e8a          # 2e8a:0013 Raspberry Pi USB Gadget
ping -c3 10.42.0.1
ssh faci-pi-zero-usb 'hostname'
```

## 6. Arranque con escritorio y apagado por inactividad

### 6.1 Target por defecto

```bash
sudo dry-devil-kiosk on                  # opt-in del kiosco; fija graphical.target
systemctl get-default                    # graphical.target
```

La Pi arranca siempre con escritorio (`graphical.target`); nunca vuelve a TTY.
`display-autostart.timer` no decide si hay escritorio: asegura el target y
gestiona el apagado del panel por inactividad.

> **Regla:** `graphical.target` es el default de campo. Ningún script elimina ni
> deshabilita `display-autostart.timer` como efecto colateral. `dry-devil-kiosk
> off` desactiva app y screensaver pero no cambia el target ni apaga el panel;
> `dry-devil-display off` solo apaga la pantalla. Sin uso se apaga la pantalla
> (blank), no el equipo; un toque la enciende.

Sin `dry-devil-kiosk on` (o tras un `off`), el `.deb` queda instalado pero no
arranca la app ni el screensaver; en la Pi el escritorio sigue activo. En un
portátil no cambia nada del sistema.

> **Pendiente de provisión:** `setup_dry_devil.sh` fija `graphical.target` y
> después llama `dry-devil-kiosk on`. El chequeo `command -v dry-devil-kiosk`
> falla si `/usr/local/sbin` no está en `PATH`; usar la ruta absoluta
> `/usr/local/sbin/dry-devil-kiosk` y verificar marcador/timer. Ver
> [`features/field-ready/errors-and-fixes.md`](features/field-ready/errors-and-fixes.md).

### 6.2 Primer arranque automático

Instalar el `.deb` no activa el kiosco ni cambia el arranque, pero sí habilita
`dry-devil-firstboot.service` (oneshot, `Before=dry-devil-control.service dry_devil.service`). El screensaver no se ordena contra el firstboot. La
ruta rápida de §4.1 además llama `dry-devil-field prepare` de forma explícita.
En una Raspberry Pi, si no existe `/etc/dry-devil/field-configured` y
`DRY_DEVIL_AUTOPROVISION` no es `0`:

1. ejecuta `dry-devil-field prepare` (kiosco + Bluetooth + terminal + control),
2. activa la API por WiFi y garantiza un token CSPRNG en el Hive de root
   (`/root/.local/share/com.example.dry_devil`),
3. abre una ventana de pareo de `DRY_DEVIL_PAIRING_SECONDS` (300 s por defecto),
4. crea el marcador `/etc/dry-devil/field-configured` con permisos `0600`.

Configuración en `/etc/default/dry-devil`:

```sh
DRY_DEVIL_AUTOPROVISION=1    # 0 = opt-out: no prepara ni marca
DRY_DEVIL_PAIRING_SECONDS=300
```

Para conectarse desde el celular:

- **Bluetooth**: en la ventana de pareo, buscar la Pi y parear; luego abrir la
  app y elegir el equipo (sin autoconectar). La terminal usa RFCOMM canal 1 y el
  catálogo el mismo canal con el byte `0x01`.
- **WiFi**: el QR/URL usa la IP real (prefiere `10.42.0.1`, si no la primera
  IPv4 no link-local). URI:
  `drydevil://pair?v=1&host=<ip>&port=8766|8767&tls=0|1&token=<token>`.

```bash
# Leer el token sin UI (no lo rota si ya existe)
sudo /opt/dry_devil/dry_devil_provision \
  --enable-remote \
  --data-dir /root/.local/share/com.example.dry_devil \
  --print-token

curl -sS http://10.42.0.1:8766/v1/health
```

El opt-out se hace con `DRY_DEVIL_AUTOPROVISION=0` **antes** del primer arranque
(o borrando el marcador y reiniciando). El servicio no elimina ni deshabilita
`display-autostart.timer`. Guía completa:
[`features/field-ready/remote-bootstrap.md`](features/field-ready/remote-bootstrap.md).

### 6.3 Screensaver y arranque

`display-autostart.timer` dispara 5 s después del boot y ejecuta
`display-autostart.service`:

1. Asegura `graphical.target` (idempotente).
2. Detecta la LCD: `/sys/class/graphics/fb*/name` con `fb_ili9486` (lo crea
   `dtoverlay=waveshare35a`) o el GPIO de presencia si `LCD_PRESENT_GPIO>=0`
   (ver §6.6). Detecta el táctil `ADS7846 Touchscreen`.
3. Con LCD y táctil, entra en el bucle de screensaver: tras `CONFIRM_SECONDS`
   (60 s) sin toques ejecuta `dry-devil-screen off`; el siguiente toque ejecuta
   `dry-devil-screen on` y el bucle se repite.
4. Sin LCD o sin táctil, no gestiona el apagado y el escritorio sigue.

Nunca hace `isolate multi-user.target` ni toca getty/tty1: el target no cambia.

Ajustes en `/etc/default/display-autostart`:

```sh
LCD_PRESENT_GPIO=-1   # -1 = declarativo (overlay); >=0 = GPIO a GND
CONFIRM_SECONDS=60    # segundos sin toques antes de apagar el panel (0 = nunca)
FORCE_DESKTOP=0       # 1 = arrancar aunque no se detecte pantalla
```

### 6.4 Kiosco

`dry_devil.service` corre como root con `DISPLAY=:0` y
`XAUTHORITY=/var/run/lightdm/root/:0`, espera el socket `/tmp/.X11-unix/X0` y
arranca con el escritorio (`graphical.target`); el target nunca vuelve a TTY.

| Querés… | Comando |
|---|---|
| Apagar la pantalla ahora | `sudo dry-devil-screen off` |
| Encender la pantalla | `sudo dry-devil-screen on` |
| Desactivar app y screensaver (el escritorio sigue) | `sudo dry-devil-kiosk off` |
| Escritorio sin kiosco | `sudo systemctl disable --now dry_devil` |
| Kiosco a mano | `sudo systemctl start dry_devil` |
| Ver el screensaver | `journalctl -u display-autostart -b` |
| Funciones por botón (Bluetooth, terminal, pareo, pantalla) | ver [`features/field-ready/kiosk-functions.md`](features/field-ready/kiosk-functions.md) |

### 6.5 lightdm tardaba ~90 s (ya corregido en §3)

Sin KMS no existen `/dev/dri/card0` ni `renderD128`, pero
`lightdm.service` los declara en `Wants=`/`After=`. systemd agotaba el
`DefaultDeviceTimeoutSec` (90 s) antes de lanzarlo. Con
`DefaultDeviceTimeoutSec=10s` el escritorio aparece a los ~35 s.

### 6.6 Detección física del panel (opcional)

El panel **no tiene HPD/EDID**: es SPI write-only, no es HAT con EEPROM y la
Zero 2 W no mide consumo. El táctil tampoco sirve: `GPIO17` (pendown) lee `lo`
aunque el panel no esté. Las dos opciones reales son:

- **Declarativa** (por defecto): el overlay cargado = panel montado.
- **GPIO a GND** (HPD casero): puenteá un GPIO libre (p. ej. 27) a GND en el
  panel y pon `LCD_PRESENT_GPIO=27`. El script lo configura con pull-up y lo
  lee; `lo` = montado, `hi` = ausente. Requiere stacking header o soldar.

Sigue haciendo falta `dtoverlay=waveshare35a` para que exista `fb1`.

## 7. Checklist de verificación

En la Pi:

```bash
systemctl get-default                       # graphical.target
systemctl is-enabled display-autostart.timer dry_devil   # enabled enabled
ls /sys/class/graphics/                     # fb0 + fb1 (con panel)
ls /sys/class/udc                           # 3f980000.usb
ip -br addr show usb0                       # 10.42.0.1/24
journalctl -u display-autostart -b          # arranque del screensaver
dry-devil-screen status                     # estado del panel
systemd-analyze blame | head -5             # sin 90 s de lightdm
```

En el portátil:

```bash
lsusb | grep 2e8a
ping -c3 10.42.0.1
ssh faci-pi-zero-usb 'uptime -p'
```

Con panel montado y overlay activo, `journalctl -f -u display-autostart` debe
mostrar el bucle del screensaver; tras 60 s sin toques, `dry-devil-screen off`
y al tocar, `dry-devil-screen on`. `systemctl status dry_devil` debe quedar
`active (running)` con el escritorio activo.

## 8. Estado de referencia

### `config.txt` (líneas efectivas; el resto es el stock de la imagen)

```ini
hdmi_force_hotplug=1
dtparam=i2c_arm=on
dtparam=spi=on
enable_uart=1
dtparam=audio=on

dtoverlay=waveshare35a:rotate=90
#dtoverlay=ads7846,cs=1,penirq=17,penirq_pull=2,speed=1000000,keep_vref_on=1,swapxy=0,pmax=255,xohms=60,xmin=2>
hdmi_force_hotplug=1
#max_usb_current=1
hdmi_group=2
hdmi_mode=1
hdmi_mode=87
hdmi_cvt 480 320 60 6 0 0 0
hdmi_drive=2
display_rotate=0
dtoverlay=dwc2,dr_mode=peripheral
```

> El bloque HDMI está duplicado y `hdmi_mode` aparece dos veces (gana la última,
> 87): fuerza HDMI a 480x320. Es legado de la guía del LCD. Si no usás HDMI,
> podés comentar `hdmi_force_hotplug` (línea 60) y `hdmi_group`/`hdmi_mode`/
> `hdmi_cvt`/`hdmi_drive`. El panel SPI no los necesita.

### `cmdline.txt` (una línea)

```text
console=serial0,115200 console=tty1 root=PARTUUID=<el-de-tu-imagen> rootfstype=ext4 fsck.repair=yes rootwait modules-load=dwc2,g_ether quiet splash plymouth.ignore-serial-consoles ds=nocloud;i=rpi-imager-<id> cfg80211.ieee80211_regdom=AR fbcon=map:10 fbcon=font:ProFont6x11 g_ether.dev_addr=02:dd:dd:dd:dd:01 g_ether.host_addr=02:dd:dd:dd:dd:02
```

### Otros

| Fichero | Valor |
|---|---|
| `/etc/systemd/system.conf` | `DefaultDeviceTimeoutSec=10s` |
| `/etc/default/display-autostart` | ver §6.3 |
| `lightdm.conf` | `autologin-user=faci`, `autologin-session=rpd-x` |
| `/etc/X11/xorg.conf.d/99-fbdev.conf` | `Option "fbdev" "/dev/fb1"` |
| `.deb` de referencia | `0.1.2+20261103T144811Z.g9de3f23118d8` |

## 9. Límites conocidos

- **HDMI no se detecta**: el stack es fbdev legacy (sin `/sys/class/drm`). Para
  detección real hay que pasar a `dtoverlay=vc4-kms-v3d` (más CMA en 512 MB).
- **El panel SPI no se autodetecta** (§6.6). Sin overlay no hay LCD; el
  escritorio sigue activo y el panel queda iluminado en blanco porque no hay
  driver.
- Al apagar la pantalla por inactividad, el panel puede quedar con la
  retroiluminación encendida: el overlay no declara `led-gpios`, no hay control
  de brillo por software. Un toque vuelve a encenderlo (framebuffer/DPMS).
- `fbtft`/`fb_ili9486` son drivers *staging*: el kernel avisa en el log
  (`quality is unknown`) y puede cambiar entre versiones.

## 10. Reversión

```bash
# Recuperar el arranque stock (sin gadget ni LCD)
sudo cp /boot/firmware/config.txt.bak /boot/firmware/config.txt
sudo cp /boot/firmware/cmdline.txt.bak /boot/firmware/cmdline.txt
sudo sed -i 's/^#\?DefaultDeviceTimeoutSec=.*/DefaultDeviceTimeoutSec=90s/' /etc/systemd/system.conf
sudo systemctl disable display-autostart.timer dry_devil
sudo apt-get purge dry-devil
sudo reboot
```

## Referencias

- [`docs/deployment.md`](deployment.md) — build, `.deb`, logs y módulos.
- [`docs/usb-gadget.md`](usb-gadget.md) — enlace USB con portátil y Android.
- [`docs/debugging-raspi.md`](debugging-raspi.md) — SSH, túneles y depuración.
