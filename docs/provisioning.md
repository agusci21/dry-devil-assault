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
| Arranque | `multi-user.target` (headless); escritorio solo con pantalla |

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
queda headless y sin dispositivos fantasma (`fb1`, táctil).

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
| `/lib/systemd/system/display-autostart.{service,timer}` | decisión de escritorio |
| `/usr/local/sbin/display-autostart` | lógica de pantalla + toque |
| `/etc/default/display-autostart` | `CONFIRM_SECONDS`, `FORCE_DESKTOP`, `LCD_PRESENT_GPIO` |
| `/lib/systemd/system/dry-devil-control.service` | daemon headless `:8765` + API por WiFi |
| `/opt/dry_devil/dry_devil_control` | binario del daemon de control |
| `/opt/dry_devil/dry_devil_provision` | CLI headless para activar API/token |
| `/lib/systemd/system/dry-devil-btshell.service` | terminal Bluetooth (RFCOMM canal 1) |
| `/usr/local/sbin/dry-devil-btshell` | daemon `btshell.py` empaquetado |
| `/lib/systemd/system/bluetooth.service.d/compat.conf` | `bluetoothd --compat` para SPP |
| `/lib/systemd/system/dry-devil-firstboot.service` | autoprovisión del primer arranque |
| `/usr/local/sbin/dry-devil-{bluetooth,terminal,control,pairing,btagent,display,poweroff,field,kiosk}` | scripts de campo idempotentes |
| `/etc/default/dry-devil` | conffile: `DRY_DEVIL_AUTOPROVISION`, `DRY_DEVIL_PAIRING_SECONDS` |
| `/etc/default/dry-devil-btshell` | conffile: `BTSHELL_USER`, `BTSHELL_CHANNEL` |
| `/etc/logrotate.d/dry_devil` | rotación de logs |
| `/usr/share/applications/dry_devil.desktop` | lanzador |

**Instalar no activa el kiosco ni toca el arranque**, pero el `postinst` sí
habilita tres unidades de campo: `dry-devil-control`, `dry-devil-btshell` y
`dry-devil-firstboot`. Las dos unidades del kiosco llevan
`ConditionPathExists=/etc/dry_devil/kiosk`; la activación gráfica sigue siendo
explícita:

```bash
sudo dry-devil-kiosk on        # crea el marcador y habilita las unidades
sudo dry-devil-kiosk status    # comprobar
sudo dry-devil-kiosk off       # revertir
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

## 6. Arranque headless y escritorio bajo demanda

### 6.1 Target por defecto

```bash
sudo dry-devil-kiosk on                  # opt-in del kiosco en este equipo
sudo systemctl set-default multi-user.target
```

La Pi arranca a consola. Nada gráfico se inicia hasta que alguien lo pide.

> **Regla:** ningún script elimina el `display-autostart.timer` ni lo deshabilita
> como efecto colateral. El único opt-out explícito es `dry-devil-kiosk off`
> (`on` lo restaura). `multi-user.target` es el default; el timer decide si hay
> pantalla y si se confirma con un toque. Si no se usa, vuelve a headless. No
> usar `systemctl set-default graphical.target` como configuración de campo.

Sin `dry-devil-kiosk on` (o tras un `off`), el `.deb` queda instalado pero no
arranca escritorio ni app: útil para instalar en un portátil sin que cambie
nada del sistema.

> **Pendiente de provisión:** `setup_dry_devil.sh` ejecuta
> `systemctl set-default multi-user.target` (correcto) y después
> `dry-devil-kiosk on`. El chequeo `command -v dry-devil-kiosk` falla si
> `/usr/local/sbin` no está en `PATH`; usar la ruta absoluta
> `/usr/local/sbin/dry-devil-kiosk` y verificar marcador/timer. Ver
> [`features/field-ready/errors-and-fixes.md`](features/field-ready/errors-and-fixes.md).

### 6.2 Primer arranque automático

Instalar el `.deb` no activa el kiosco ni cambia el arranque, pero sí habilita
`dry-devil-firstboot.service` (oneshot, `Before=dry-devil-control.service`). La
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

### 6.3 Decisión al arrancar

`display-autostart.timer` dispara 5 s después del boot:

1. ¿Hay pantalla? Por defecto, existe `/sys/class/graphics/fb*/name` con
   `fb_ili9486` (lo crea `dtoverlay=waveshare35a`). Si `LCD_PRESENT_GPIO>=0`,
   manda ese GPIO (ver §6.6).
2. Con pantalla: `systemctl start graphical.target` → lightdm + kiosco.
3. Espera `CONFIRM_SECONDS` (60 s) un evento en `/dev/input/event*` del táctil
   ADS7846. **Con toque** conserva el escritorio; **sin toque** vuelve a
   `multi-user.target`, limpia el panel y repinta la consola.

Ajustes en `/etc/default/display-autostart`:

```sh
LCD_PRESENT_GPIO=-1   # -1 = declarativo (overlay); >=0 = GPIO a GND
CONFIRM_SECONDS=60    # 0 = no pedir confirmación
FORCE_DESKTOP=0       # 1 = arrancar aunque no se detecte pantalla
```

### 6.4 Kiosco

`dry_devil.service` corre como root con `DISPLAY=:0` y
`XAUTHORITY=/var/run/lightdm/root/:0`, espera el socket `/tmp/.X11-unix/X0` y
solo arranca con `graphical.target` (headless = nunca).

| Querés… | Comando |
|---|---|
| Escritorio ahora | `sudo systemctl start graphical.target` |
| Escritorio sin kiosco | `sudo systemctl disable --now dry_devil` |
| Kiosco a mano | `sudo systemctl start dry_devil` |
| Diagnóstico: forzar escritorio siempre (no usar en campo) | `sudo systemctl set-default graphical.target` y volver a `multi-user.target` |
| Ver la decisión del arranque | `journalctl -u display-autostart -b` |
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
systemctl get-default                       # multi-user.target
systemctl is-enabled display-autostart.timer dry_devil   # enabled enabled
ls /sys/class/graphics/                     # fb0 + fb1 (con panel)
ls /sys/class/udc                           # 3f980000.usb
ip -br addr show usb0                       # 10.42.0.1/24
journalctl -u display-autostart -b          # decisión del arranque
systemd-analyze blame | head -5             # sin 90 s de lightdm
```

En el portátil:

```bash
lsusb | grep 2e8a
ping -c3 10.42.0.1
ssh faci-pi-zero-usb 'uptime -p'
```

Con panel montado y overlay activo, `journalctl -f -u display-autostart` debe
mostrar `esperando un toque…`; al tocar, `toque detectado, escritorio
confirmado` y luego `systemctl status dry_devil` → `active (running)`.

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
- **El panel SPI no se autodetecta** (§6.6). Sin overlay, la pantalla queda
  iluminada en blanco porque no hay driver.
- Tras volver a headless, el panel queda con retroiluminación encendida: el
  overlay no declara `led-gpios`, no hay control de brillo por software.
- `fbtft`/`fb_ili9486` son drivers *staging*: el kernel avisa en el log
  (`quality is unknown`) y puede cambiar entre versiones.

## 10. Reversión

```bash
# Recuperar el arranque stock (sin gadget ni LCD)
sudo cp /boot/firmware/config.txt.bak /boot/firmware/config.txt
sudo cp /boot/firmware/cmdline.txt.bak /boot/firmware/cmdline.txt
sudo sed -i 's/^#\?DefaultDeviceTimeoutSec=.*/DefaultDeviceTimeoutSec=90s/' /etc/systemd/system.conf
sudo systemctl set-default graphical.target
sudo systemctl disable display-autostart.timer dry_devil
sudo apt-get purge dry-devil
sudo reboot
```

## Referencias

- [`docs/deployment.md`](deployment.md) — build, `.deb`, logs y módulos.
- [`docs/usb-gadget.md`](usb-gadget.md) — enlace USB con portátil y Android.
- [`docs/debugging-raspi.md`](debugging-raspi.md) — SSH, túneles y depuración.
