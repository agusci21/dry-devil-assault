# Despliegue

> Reconstrucción completa desde una imagen limpia (copia de seguridad del
> dispositivo): [`docs/provisioning.md`](provisioning.md).

## Requisitos del dispositivo

- Raspberry Pi Zero 2 W (o Pi 5) con **Raspberry Pi OS 64-bit**.
- LCD SPI 3.5" (MPI3501) configurado con el driver SPI correspondiente.
- La app corre **como root** (ver `docs/adr/0003-privilege-model-root.md`).

## Compilar el .deb

La versión del paquete se autogenera: no hace falta subir el `version` del
`pubspec.yaml` para que la Pi reinstale. Cada build lleva un timestamp UTC, así
que la versión siempre crece.

```bash
./scripts/buildx.sh                    # amd64 + arm64, VERSION autogenerada
# o solo arm64:
PLATFORMS=linux/arm64 ./scripts/buildx.sh

# fijando la versión a mano (sin timestamp ni hash):
VERSION=0.1.2 ./scripts/buildx.sh
```

Con `VERSION` sin definir, el script compone
`<base pubspec>+<UTC stamp>.g<hash12>`, por ejemplo
`0.1.2+20261028T111148Z.gad6bf0b9af9d`, y el paquete se llama
`dry_devil_0.1.2+20261028T111148Z.gad6bf0b9af9d_arm64.deb`. Si defines
`VERSION`, se usa literal (sin timestamp ni hash) y el deploy reinstalará
siempre, porque no hay sufijo `.g<hash>` que comparar.

Salida: el `.deb` arm64 más reciente bajo `dist/` (Buildx puede dejarlo en
`dist/` o en `dist/linux_arm64/`).

> El build arm64 usa emulación QEMU (lento). Alternativa: compilar nativo en
> la Pi con `build-deb-package.sh --platforms=linux/arm64 --native`, que hace
> `flutter build linux --release` y `dpkg-deb` sin Docker.

### Qué cubre el hash

El hash de 12 caracteres se calcula sobre el contenido de `lib/`,
`pubspec.yaml` y `pubspec.lock` (rutas relativas, sin `mtime`). Los scripts de
despliegue comparan el sufijo `.g<hash12>` de la versión instalada en la Pi con
el del `.deb`; **no** comparan el número de versión completo. Por eso:

- un cambio en `lib/` o en cualquiera de los dos pubspec cambia el hash y
  fuerza la reinstalación;
- un cambio solo en `docs/` o `test/` no cambia el hash y el deploy se salta.

> El hash **no** cubre `Dockerfile`, la versión de Flutter ni `packaging/`
> (systemd, postinst, control). Si cambias solo eso, el deploy se saltará
> (`status=skipped`); usa `FORCE=1` para reconstruir/reinstalar.

## Instalar

```bash
sudo dpkg -i "$(ls -t dist/dry_devil_*_arm64.deb | head -n1)"
```

Esto instala **el `.deb` arm64 más reciente** en `/opt/dry_devil/`, registra el
servicio systemd y un `.desktop`. El nombre incluye timestamp y hash; el glob
puede expandir a varios paquetes (`dist/` suele acumular builds antiguos), así
que se elige el más nuevo con `ls -t` para que `dpkg` reciba un solo archivo.

**Instalar no activa ninguna opción.** El `postinst` deja activos los servicios
de control remoto y terminal Bluetooth (para que el equipo sea accesible aunque
no haya UI), pero no habilita el arranque automático de la app, la pantalla ni
ningún “modo”. Cada opción se activa desde la UI (Ajustes → Servicios del
equipo) o con sus scripts:

```bash
sudo dry-devil-autostart on    # iniciar la app con el sistema
sudo dry-devil-display on      # pantalla y screensaver
sudo dry-devil-terminal on     # terminal Bluetooth
sudo dry-devil-control on      # API de control
```

Fuera de la Pi el paquete también funciona: la app se lanza a mano desde el
`.desktop` y no arranca sola salvo que se active el autostart.

### Copiar e instalar desde el portátil

```bash
./scripts/copy_and_install_in_raspi.sh                      # faci@faci-pi-zero.local
./scripts/copy_and_install_in_raspi.sh faci@192.168.1.50    # otro host
RASPI_HOST=faci@faci-pi-zero ./scripts/copy_and_install_in_raspi.sh
FORCE=1 ./scripts/copy_and_install_in_raspi.sh              # reinstala aunque no haya cambios
```

El script consulta la arquitectura del equipo remoto
(`dpkg --print-architecture`) y coge el `.deb` **amd64 o arm64** más reciente
bajo `dist/` (`dist/` o `dist/linux_<arch>/`). Después consulta la versión
instalada (`dpkg-query -W -f='${Version}' dry-devil`). Si el sufijo `.g<hash12>`
coincide con el del `.deb`, imprime `status=skipped` y **no copia ni instala**.
Si no coincide, copia a `/tmp`, instala con `apt-get install` (resuelve
`libgtk-3-0`/`liblzma5`) e imprime `status=installed`. Los `.deb` antiguos sin
`.g<hash>` se instalan siempre. Si el nombre no resuelve por mDNS, usa el sufijo
`.local`.

## Scripts interactivos de build y deploy

Dos envoltorios sobre los scripts de siempre: preguntan las arquitecturas al
compilar y el equipo destino al instalar. Sin TTY no hay menú; se usan flags o
variables.

| Script | Hace | Flags |
|---|---|---|
| `scripts/build-deb-package.sh` | Elige arquitecturas y compila los `.deb` | `--platforms <csv>`, `--version <v>`, `--native`, `--docker`, `-h` |
| `scripts/deploy-deb-package.sh` | Elige destino y delega copia + instalación | `--host <usuario@host>`, `--force`, `-h` |

### Build: elegir arquitecturas

```bash
./scripts/build-deb-package.sh          # menú, ambas arquitecturas marcadas
```

Teclas: ↑/↓ (o `k`/`j`) mover, espacio marcar/desmarcar, `a` todas, `n`
ninguna, Enter confirmar, `q`/ESC cancelar (no compila y sale con 3). Las
opciones son `linux/amd64` y `linux/arm64`; cualquier otra se rechaza. Con
`--platforms`/`PLATFORMS` definido no se pregunta la arquitectura (el menú
Nativo/Docker de abajo sí puede aparecer):

```bash
./scripts/build-deb-package.sh --platforms=linux/arm64
PLATFORMS=linux/arm64 ./scripts/build-deb-package.sh </dev/null   # sin TTY, CI
./scripts/build-deb-package.sh --platforms linux/amd64,linux/arm64 --version 0.1.2
```

Si la arquitectura del host está entre las elegidas (una o varias)
(`dpkg --print-architecture`, fallback `uname -m`), hay dos caminos de build y
el script pregunta cuál usar cuando hay TTY y no se pasó flag:

- **`--native`**: compila en el host, sin Docker (`flutter pub get`, `flutter
  build linux --release`, `dart compile exe` del control y del provision, y
  `dpkg-deb --build`). Si además elegiste otra arquitectura, la omite con un
  aviso: no hay cross-compile x64 ↔ arm64.
- **`--docker`**: usa `scripts/buildx.sh` (buildx) para todas las plataformas
  elegidas.

```bash
./scripts/build-deb-package.sh --platforms=linux/amd64 --native   # sin Docker
```

En el menú interactivo, si están marcadas amd64 y arm64, la pregunta es
“Nativo (sólo amd64, sin Docker)” o “Docker/buildx (todas)”; elegir Nativo compila
sólo la del host. Sin TTY y sin flag se usa Docker, avisando por stderr que se
puede forzar `--native`. Si la arquitectura del host **no** está entre las
elegidas (por ejemplo arm64 en un portátil amd64), `--native` es un error:
sigue haciendo falta Docker/QEMU, o compilar nativo en la arquitectura destino
(la propia Pi). `--native` y `--docker` juntos es un error de uso.

Prerequisitos del camino nativo (no se instalan solos): `flutter` (3.47.5, la
misma versión que fija el `Dockerfile`; si difiere sólo se avisa), `dart`,
`dpkg-deb`, `cmake`, `ninja`, `pkg-config`, `clang`, `libgtk-3-dev` y
`liblzma-dev`. En Debian/Ubuntu:

```bash
sudo apt-get install clang cmake ninja-build pkg-config \
  libgtk-3-dev liblzma-dev dpkg-dev
```

Al terminar lista los `.deb` de `dist/` (marcando los nuevos) y emite
`status=built platforms=<csv>`.

### Deploy: elegir equipo

```bash
./scripts/deploy-deb-package.sh         # menú de destino
```

El menú lista los `Host` literales de `~/.ssh/config` (ignora `*`, `?` y `!`)
con `alias  usuario@host:puerto` cuando el bloque los declara, más
**Otro (host o IP)**. En «Otro» pide host/IP y, si no lleva `@`, el usuario
(por defecto tu usuario local). Para saltar el menú:

```bash
./scripts/deploy-deb-package.sh --host faci-pi-5            # alias de ~/.ssh/config
./scripts/deploy-deb-package.sh --host faci@192.168.1.50    # host o IP directa
FORCE=1 ./scripts/deploy-deb-package.sh --host faci-pi-5    # reinstala igual
```

### Variables y modo no interactivo

| Variable | Script | Efecto |
|---|---|---|
| `PLATFORMS` | build | Plataformas separadas por coma (`linux/amd64`, `linux/arm64`); equivale a `--platforms` |
| `VERSION` | build | Versión literal del paquete; si se omite, se autogenera con timestamp y hash |
| `DEB_DIR` | deploy | Directorio de los `.deb` (por defecto `dist/`) |
| `FORCE` | deploy | `1` reinstala aunque el hash coincida; equivale a `--force` |

Sin TTY no se dibuja ningún menú: el build usa `PLATFORMS` o compila ambas
plataformas avisando por stderr (`⚠ sin TTY: ...`), y el deploy exige
`--host`/`RASPI_HOST` y falla con un mensaje claro en vez de esperar.

### Multiarch

`copy_and_install_in_raspi.sh` ya no exige arm64: lee la arquitectura remota y
elige el `.deb` de esa arquitectura. Si el host responde `armhf`/`i386`, o no
hay build para su arquitectura en `DEB_DIR`, aborta sin instalar y sugiere cómo
compilarlo con `build-deb-package.sh` (`PLATFORMS=linux/<arch>`).

### Recompilar, desinstalar, instalar y ver logs en un paso

```bash
./scripts/redeploy_raspi.sh
RASPI_HOST=faci@192.168.1.50 ./scripts/redeploy_raspi.sh
REBUILD=0 ./scripts/redeploy_raspi.sh      # no pregunta: reutiliza el .deb de dist/
REBUILD=1 ./scripts/redeploy_raspi.sh      # no pregunta: compila y reinstala
FORCE=1 ./scripts/redeploy_raspi.sh        # recompila y reinstala aunque no haya cambios
SKIP_BUILD=1 ./scripts/redeploy_raspi.sh   # reutiliza el .deb más reciente de dist/
```

Antes de conectar o compilar, el script pregunta:

```text
¿Compilar la app de nuevo antes de desplegar? [Y/n]
```

- `Y` (Enter): borra `dist/`, compila el `.deb` arm64 y fuerza la
  reinstalación, aunque el hash no haya cambiado.
- `n`: reutiliza el `.deb` más reciente de `dist/` (equivale a
  `SKIP_BUILD=1`). Si no hay ningún `.deb`, el script avisa y compila igual.
- En CI o sin terminal interactiva no se queda esperando: compila por defecto.
  Para reutilizar el paquete, usá `REBUILD=0` o `SKIP_BUILD=1`.

El script calcula el hash local y consulta la versión instalada en la Pi. Si
coinciden, `FORCE!=1` y el operador eligió no recompilar, termina con
`status=skipped` **antes** de borrar `dist/`, compilar, purgar o reiniciar. Si
hay cambios (o se pidió recompilar), el orden es: borra `dist/`, compila el
`.deb` arm64 (salvo `SKIP_BUILD=1`), lo copia a la Pi, detiene y purga la
versión anterior, instala el paquete nuevo, reinicia el servicio y muestra los
últimos ochenta logs. Pide la contraseña de `sudo` en la Pi una sola vez
(desinstalar e instalar van en la misma sesión SSH).

`SKIP_BUILD=1` solo tiene sentido si el `.deb` más reciente de `dist/`
corresponde a las fuentes actuales; si no hay cambios tampoco instala.
`copy_and_install_in_raspi.sh` no compila: asume que el `.deb` ya existe en
`dist/`.

### Probar el helper de versionado

```bash
./scripts/test_version.sh
```

Test bash autónomo de `scripts/lib/version.sh` (hash, versión y selección del
`.deb`). No usa red, Docker, SSH ni Flutter, así que corre en CI y en local sin
dependencias.

## Conectar la Pi al portátil por USB

La Zero 2 W puede exponer su puerto USB (OTG) como placa de red Ethernet
emulada (`usb0`, `10.42.0.1/24`), sin depender del Wi-Fi: ~0,2 ms de latencia y
~27 MB/s. Deja a mano el host `10.42.0.1` para los scripts:

```bash
RASPI_HOST=faci@10.42.0.1 ./scripts/redeploy_raspi.sh
ssh faci-pi-zero-usb        # alias opcional en ~/.ssh/config
```

Configuración del gadget, IP fija, perfil del portátil, móvil Android, DHCP
opcional y troubleshooting: [`docs/usb-gadget.md`](usb-gadget.md).

### Puerto de datos USB

En una Pi Zero/Zero W/Zero 2 W el único puerto de datos puede ser **gadget**
(red `usb0`) o **host**. Se elige en **Ajustes → Puerto único USB** o con el
script empaquetado:

```bash
sudo dry-devil-data-port status --json
sudo dry-devil-data-port gadget   # dr_mode=peripheral + g_ether
sudo dry-devil-data-port host     # dr_mode=host, sin g_ether
```

El cambio **no se aplica en caliente**: requiere reinicio. El script no reinicia
y devuelve `reboot_required`; la UI y la API lo informan. Crea `.bak` la primera
vez y, en equipos sin UDC, responde `supported=false` (el elemento de Ajustes se
oculta). Detalle: [`features/data-port/overview.md`](features/data-port/overview.md).

## Arranque: escritorio siempre y apagado por inactividad

El `.deb` instala estas piezas. No hay “modo campo” ni preparación conjunta:

| Pieza | Función |
|---|---|
| `display-autostart.timer` → `display-autostart.service` | Opción de pantalla: detecta LCD/táctil y gestiona el apagado por inactividad. Se habilita con `dry-devil-display on` |
| `dry_devil.service` | App de escritorio. Se habilita con `dry-devil-autostart on`; no depende de la pantalla para el control remoto |
| `dry-devil-control.service` | Daemon headless (root): NDJSON en `127.0.0.1:8765` y API HTTP/HTTPS `8766`/`8767` si `remoteApiEnabled` |
| `dry-devil-btshell.service` | Terminal Bluetooth sobre RFCOMM raw canal 1 (`Requires=bluetooth.service`). **Opcional: instalarla no la habilita** |
| `/usr/local/sbin/dry-devil-bt-reset` | Reset de fábrica de BlueZ con backup; quita bonds, overrides y `--compat` |
| `/usr/local/sbin/dry-devil-{bluetooth,terminal,control,autostart,pairing,btagent,display,poweroff}` | Scripts idempotentes con acciones `{on,off,status}` y `--json` |
| `/usr/local/sbin/dry-devil-data-port` | Elige el rol gadget/host del único puerto USB de datos en Pi Zero; informa `supported` y `reboot_required` |
| `dry-devil-screen` | Controla solo el panel (`on`/`off`/`status`) vía `xset`/DPMS y fallback `/sys/class/graphics/fb*/blank`; nunca cambia el target |
| `/usr/local/sbin/dry-devil-btshell` | Copia empaquetada de `scripts/bt/btshell.py` |
| `/opt/dry_devil/dry_devil_provision` | CLI headless: activa la API por WiFi y gestiona el token en el Hive de root |
| `/etc/default/dry-devil-btshell` | Conffile de la terminal (`BTSHELL_USER`, `BTSHELL_CHANNEL`) |

La ventana detecta el monitor al arrancar: si mide **480x320 o menos**, se abre
fullscreen y sin decoraciones (sin cerrar, minimizar ni maximizar); en un monitor
normal se abre como ventana centrada, como máximo al 90 % del tamaño del monitor.
No es un modo configurable; el autostart sigue siendo una opción aparte.

`graphical.target` es el default del escritorio. Apagar o deshabilitar la app no
cambia el target ni apaga la pantalla: son opciones independientes. El
screensaver se configura en `/etc/default/display-autostart`:

```sh
CONFIRM_SECONDS=60   # segundos sin toques antes de apagar el panel (0 = nunca)
FORCE_DESKTOP=0      # 1 = gestionar el apagado aunque no se detecte LCD
```

Con LCD y táctil detectados, tras 60 s sin toques el servicio ejecuta
`dry-devil-screen off`; el siguiente toque ejecuta `dry-devil-screen on` y el
bucle se repite. No cambia el target ni detiene X/lightdm. Si no hay LCD o no
hay táctil, no gestiona el apagado y el escritorio sigue. Con el overlay
comentado no existe el framebuffer del panel, así que tampoco hay
apagado automático.

### Detección física del panel (opcional)

El panel SPI **no tiene HPD ni EDID**: es write-only, no es HAT con EEPROM y la
Zero 2 W no tiene sensor de consumo. Tampoco sirve el táctil: `GPIO17`
(pendown del ADS7846) lee `lo` aunque el panel no esté montado.

Si querés detección real de presencia, usá un GPIO libre como "HPD casero":
puentealo a GND en el conector del panel y configurá:

```sh
# /etc/default/display-autostart
LCD_PRESENT_GPIO=27   # -1 = desactivado (usa el overlay como declaración)
```

El script lo pone como entrada con pull-up y lo lee: `lo` (0 V) = panel
montado, `hi` = ausente. Requiere stacking header o soldar un cable, porque el
módulo tapa los 40 pines. Sigue haciendo falta `dtoverlay=waveshare35a` para que
exista el framebuffer `fb1`.

La detección disponible es el framebuffer `fb_ili9486` que crea
`dtoverlay=waveshare35a` (pantalla SPI 3.5"). Si no hay panel, dejá el overlay
comentado: no se detecta LCD y el screensaver no apaga nada; el escritorio sigue
activo:

```ini
# /boot/firmware/config.txt
#dtoverlay=waveshare35a:rotate=90
```

| Querés… | Hacer |
|---|---|
| Arrancar con escritorio | Nada: `graphical.target` es el default |
| Apagar la pantalla ahora | `sudo dry-devil-screen off` (o el botón “Pantalla” de la UI) |
| Encender la pantalla | `sudo dry-devil-screen on` |
| Deshabilitar app y screensaver | `sudo dry-devil-autostart off` y `sudo dry-devil-display off` |
| Escritorio sin la app | `sudo systemctl disable --now dry_devil` |
| Arrancar la app a mano | `sudo systemctl start dry_devil` |
| Comprobar el screensaver | `systemctl status display-autostart.service` y `journalctl -u display-autostart` |

Diagnóstico rápido:

```bash
systemctl get-default                    # graphical.target
journalctl -u display-autostart -b --no-pager
dry-devil-screen status
```

La app corre como root con `DISPLAY=:0` y
`XAUTHORITY=/var/run/lightdm/root/:0` (Xorg de lightdm con autologin).

### lightdm tarda ~90 s en arrancar (sin /dev/dri)

En el stack legacy fbdev no existen `/dev/dri/card0` ni `renderD128`, pero
`lightdm.service` los declara en `Wants=`/`After=`. systemd agota el
`DefaultDeviceTimeoutSec` (90 s por defecto) antes de lanzar lightdm, así que
`graphical.target` tarda ~100 s en alcanzarse.

Arreglo (sin tocar el stack gráfico):

```bash
sudo sed -i 's/^#DefaultDeviceTimeoutSec=90s/DefaultDeviceTimeoutSec=10s/' /etc/systemd/system.conf
sudo systemctl daemon-reexec
```

Alternativa: habilitar `dtoverlay=vc4-kms-v3d` para que exista `/dev/dri` (más
memoria CMA en 512 MB y cambia el stack; necesario si algún día querés detección
por HDMI).

> HDMI: todavía **no** se detecta. El stack legacy fbdev no expone presencia
> (`hdmi_force_hotplug=1` fuerza "conectado" y no hay `/sys/class/drm`). Para
> añadirlo hay que pasar a `dtoverlay=vc4-kms-v3d` y leer
> `/sys/class/drm/card*-HDMI-A-1/status` en el script.

> La pantalla SPI no se puede detectar por software: `fb_ili9486` y el táctil
> ADS7846 se registran aunque el panel no esté montado (verificado), `GPIO17`
> lee `lo` siempre y no hay sensor de consumo en la Zero 2 W. Por defecto el
> overlay es la declaración; para presencia real usá `LCD_PRESENT_GPIO`.

## Auditoría de logs por SSH

El `.deb` crea `/var/log/dry_devil/` (`LogsDirectory=dry_devil`) y el servicio
queda con `SyslogIdentifier=dry_devil`. La ruta, el nivel y la consola `/debug`
se configuran desde **Ajustes** y se guardan en Hive; no hay variables de
entorno para esto.

- Log principal (predeterminado): `/var/log/dry_devil/dry_devil.log`
  (JSON Lines). Si se elige otro directorio en Ajustes, el fichero se llama
  igual (`dry_devil.log`) dentro de esa carpeta.
- Rotación propia: 1 MiB × 3 backups (`dry_devil.log.1…3`).
- Rotación externa: `/etc/logrotate.d/dry_devil` (semanal, copias fechadas y
  comprimidas).
- Copia en journald: `journalctl -u dry_devil`.

Diagnóstico rápido:

```bash
sudo tail -f /var/log/dry_devil/dry_devil.log
sudo grep -E '"level":"(error|fatal)"' /var/log/dry_devil/dry_devil.log
sudo journalctl -u dry_devil -b --no-pager
```

Ver la guía completa de eventos, filtros `jq` y recogida de evidencia en
[`docs/logging.md`](logging.md).

## Consola web de depuración (`/debug`)

El `.deb` puede servir una consola HTTP dentro de la app. Está **desactivada
por defecto**; se activa en **Ajustes → Consola de depuración**, se elige el
puerto (80 por defecto), se guarda y se reinicia:

```bash
# Desde el portátil, en la misma LAN
http://faci-pi-zero.local/debug
http://<ip-de-la-pi>/debug
```

- Como el servicio corre con `User=root`, el puerto 80 funciona sin pasos
  extra. En desarrollo sin root usa 8080.
- Página con eventos en vivo (SSE), backlog de 500 entradas y 4 clientes como
  máximo. Equivalente JSON: `http://<pi>/debug/events.json`.
- **No tiene autenticación ni TLS.** Cualquiera en la LAN puede leer los logs
  (IPs, BSSIDs, errores, comandos). Úsalo solo en una red de confianza y nunca
  lo expongas a Internet.
- Si no lo quieres disponible, desactívalo en Ajustes y reinicia.
- Si el bind falla, la app sigue y el log registra `debug_http.start_failed`.
  No hay fallback automático de puerto.

### Firewall

Si la Pi usa `ufw`, abre el puerto elegido solo para tu LAN:

```bash
sudo ufw allow from 192.168.1.0/24 to any port 80 proto tcp
# o, si no usas ufw, revisa nftables/iptables
```

### En desarrollo (`raspi_debug.sh`)

`flutter run` no corre como root, así que el 80 dará `EACCES`. Abre **Ajustes**
en la app de la Pi (o en la variante X11), elige un directorio escribible y un
puerto alto (8080), guarda y reinicia. Si quieres el 80, ejecuta con
`RASPI_SUDO=1` y `sudo` sin contraseña.

El log de la sesión de debug queda en el directorio elegido. `raspi: logs en
vivo` lo localiza automáticamente y la consola `/debug` muestra los eventos en
el navegador.

## API de control por WiFi y hotspot

La API de control puede exponerse en la red local además del loopback. Se
configura en **Ajustes → API por WiFi** y está **apagada por defecto**.

| Servicio | Puerto | Uso |
|---|---|---|
| `dry-devil-control` (headless) | `127.0.0.1:8765` | Bluetooth y TCP local; siempre loopback |
| API por WiFi — HTTP | `0.0.0.0:8766` | control NDJSON/WebSocket, opt-in |
| API por WiFi — HTTPS | `0.0.0.0:8767` | igual, con TLS autofirmado |

- En la **Raspberry Pi**, el listener pertenece a `dry-devil-control.service`
  (root): lee `remoteApiEnabled` del Hive compartido y sirve `8766` **o** `8767`
  (nunca ambos). La app **delega**: reinicia la unit
  (`systemctl restart dry-devil-control`) y sondea el puerto; no bindea desde el
  proceso gráfico. Así se evita el `EADDRINUSE` de dos procesos peleando por el
  mismo puerto.
- En **desktop/x86 sin la unit**, la app bindea el listener in-process. La
  delegación devuelve `null` si la unit no existe, el `restart` falla o el
  puerto no llega a escuchar; en ese caso la app intenta el bind in-process y,
  si el daemon todavía retiene el puerto, devuelve el error normalizado en vez
  de tumbar el proceso.
- Exige `Authorization: Bearer <token>` (o `?token=`) salvo que se desactive
  **Exigir token** en Ajustes. El token se genera con CSPRNG en el Hive de root
  y se puede regenerar; `dry_devil_provision --print-token` lo lee sin UI.
- `GET /v1/health` no pide token; el resto de rutas sí. Un segundo cliente de
  control recibe `409 busy`.
- El QR/URI usa la **IP real** del equipo vía `ILocalAddressSource`: prefiere
  `10.42.0.1` y, si no existe, la primera IPv4 no link-local. No se usa
  `127.0.0.1` en el QR.
- Contrato, endpoints y ejemplos: [`features/control-api/protocol.md`](features/control-api/protocol.md).

### Certificado autofirmado

HTTPS usa `/etc/dry-devil/tls/cert.pem` y `/etc/dry-devil/tls/key.pem`. Si no
existen, el runtime que sirve el listener (el daemon en la Pi, la app en
desktop) los genera con `openssl` (RSA 2048, 825 días, `CN=dry-devil`,
SAN `DNS:dry-devil`, `IP:10.42.0.1`, `IP:127.0.0.1`). El cliente debe aceptar el
certificado o fijar su huella; **no hay CA pública**. Para regenerarlo, detén la
API, borra el par y vuelve a activarla:

```bash
sudo rm -f /etc/dry-devil/tls/cert.pem /etc/dry-devil/tls/key.pem
# Ajustes → API por WiFi: guardar de nuevo (o reiniciar la app con HTTPS activo)
```

Si usas `ufw`, abrí solo los puertos elegidos a la red autorizada:

```bash
sudo ufw allow from 10.42.0.0/24 to any port 8766 proto tcp
sudo ufw allow from 10.42.0.0/24 to any port 8767 proto tcp
```

### Hotspot propio (`hostapd` + `dnsmasq`)

El `.deb` instala el script y la unit, pero **no habilita la unit**: el AP se
levanta bajo demanda desde **Red WiFi propia** o a mano.

```bash
sudo systemctl start dry-devil-hotspot
sudo systemctl stop dry-devil-hotspot
systemctl status dry-devil-hotspot

# equivalente directo
sudo /usr/local/sbin/dry-devil-hotspot start
sudo /usr/local/sbin/dry-devil-hotspot status
```

- La app escribe `/etc/dry-devil/hotspot.env` (`0600`) antes de arrancar; si no
  existe o no tiene SSID/contraseña, el script falla con un mensaje claro.
- Red: `10.42.0.1/24`, DHCP `10.42.0.10..50`, WPA2. SSID oculto por defecto.
- `hostapd`, `dnsmasq-base`, `network-manager` e `iw` están en `Recommends`; si
  faltan, `sudo apt-get install -y --no-install-recommends hostapd dnsmasq-base network-manager iw`.
  `dnsmasq-base` aporta solo el binario, sin el daemon del sistema.
- **Una sola radio**: si `wlan0` está asociada a la red del cliente, no puede
  ser AP a la vez. El script **libera la interfaz automáticamente** (saca
  `wlan0` de NetworkManager con `nmcli device set wlan0 managed no`, hace flush
  de IPs y asigna `10.42.0.1/24`) y, al parar, vuelve a `managed yes` (NM
  reconecta) y borra la IP. No hace falta parar `NetworkManager` a mano.

  Levantar el AP **corta la WiFi cliente de la Pi y el SSH por `wlan0`**; usá
  el enlace USB (`usb0`) o la consola local durante el cambio.

- **Conflicto con `dnsmasq.service`**: si el daemon del sistema está activo,
  ocupa el puerto 53 y `dnsmasq` del AP fallaba con `failed to create listening
  socket for 10.42.0.1: La dirección ya se está usando` (el AP aparecía y
  desaparecía). El script lo detiene mientras el AP está arriba y lo vuelve a
  arrancar al parar. Para evitarlo de raíz, el `.deb` recomienda `dnsmasq-base`
  en lugar de `dnsmasq`.

- Al conectar un equipo al AP, el acceso SSH es:

  ```bash
  ssh <usuario>@10.42.0.1
  ```

  Si SSH no está activo: `sudo systemctl enable --now ssh`. El panel muestra el
  aviso cuando `ssh.service` está inactivo.

- **Control desde el celular**:
  1. Escaneá el QR WiFi del panel y unite a `DryDevil-XXXXXX`.
  2. Abrí **Ajustes → API por WiFi** en la UI y activala.
  3. Escaneá el QR de control (`drydevil://pair?...&token=...`): con el AP
     arriba el host es `10.42.0.1`; en LAN es la IP de `wlan0`.
  4. La app móvil habla con `http://10.42.0.1:8766` (o HTTPS `8767`) usando el
     token Bearer del QR. `127.0.0.1:8765` es solo loopback.

  El AP **no enruta a Internet**: Android puede pedir si mantener esta WiFi sin
  conectividad; aceptá **mantener esta WiFi** para que no la descarte.

> **Opciones independientes:** ni el hotspot, ni su script, ni la API por WiFi
> tocan el autostart de la app, el screensaver ni el target por defecto de
> systemd.

Detalle de la feature: [`features/wifi-hotspot/overview.md`](features/wifi-hotspot/overview.md),
[`flow.md`](features/wifi-hotspot/flow.md) y
[`data-model.md`](features/wifi-hotspot/data-model.md).

## Depurar desde el portátil (SSH)

Para reproducir fallos de la Pi sin teclear en el LCD, el proyecto incluye
lanzamientos de VS Code que ejecutan `flutter run` en la Pi y adjuntan el
depurador por un túnel SSH:

```bash
./scripts/raspi_debug.sh setup-key      # una vez
./scripts/raspi_debug.sh doctor
./scripts/raspi_debug.sh setup-flutter  # si falta Flutter en la Pi
```

En VS Code, elige **Raspberry Pi · depurar (SSH)** o la variante root. El
terminal de la tarea muestra el build y los errores de la app; la tarea
`raspi: terminal` abre una shell remota y `raspi: logs en vivo` sigue el log.
Guía completa: [`docs/debugging-raspi.md`](debugging-raspi.md).

## Herramientas nativas (root)

Las features de auditoría ejecutarán herramientas nativas. Instalar en el
dispositivo:

```bash
# nmap es recomendado (módulo Nmap y ayuda de Bettercap) pero opcional
sudo apt-get install -y nmap aircrack-ng iw hashcat pocl-opencl-icd
# opcional para HCX y conversión .22000:
sudo apt-get install -y hcxtools hcxdumptool
# opcional: motor de descubrimiento del módulo Bettercap
sudo apt-get install -y bettercap
# opcional: familias de recursos (DHCP/ARP/MAC) del módulo DoS
sudo apt-get install -y yersinia iputils-arping dsniff
```

El `.deb` solo declara librerías en `Depends` (`libgtk-3-0`, `liblzma5`).
`hostapd`, `dnsmasq-base`, `network-manager` e `iw` quedan en `Recommends`
(`Recommends: hostapd, dnsmasq-base, network-manager, iw`): el hotspot propio y
la red gestionada los necesitan, pero un portátil puede instalar el paquete sin
ellos; `nmap`, `aircrack-ng`, `hashcat`, `pocl-opencl-icd`, `hcxtools`,
`bettercap`, `hcxdumptool`, `yersinia`, `iputils-arping` y `dsniff` en
`Suggests`. En la
Pi las instala `scripts/raspberry-pi/setup_dry_devil.sh` (o la tarjeta
**Software requerido**); así, instalar el paquete en un portátil no arrastra el
stack de cracking ni las herramientas opcionales.

**`nmap` es opcional/recomendado.** La app arranca y funciona sin él:

- el módulo **Nmap** interactivo lo exige para escanear y falla de forma
  controlada si falta;
- el módulo **Bettercap** lo usa solo como ayuda opcional en segundo plano
  (Ajustes → Bettercap). Si falta, avisa una vez
  (`Ayuda Nmap no disponible`) y sigue con su descubrimiento nativo.

### Hashcat (cracking WPA)

El módulo Hashcat necesita el binario `hashcat` y un **ICD de OpenCL** que
exponga al menos un dispositivo:

```bash
hashcat --version
hashcat -I        # backends, dispositivos e índices que ofrece el wizard
```

- **CPU (recomendado en la Pi)**: `pocl-opencl-icd` implementa OpenCL sobre la
  CPU e instala `/etc/OpenCL/vendors/pocl.icd`. Es lo que usa la Pi Zero 2 W; lo
  instala el script de aprovisionamiento (o la tarjeta de software).
- **GPU**: instala el ICD del fabricante (por ejemplo, el paquete
  `nvidia-opencl-icd` o `intel-opencl-icd`; en Debian algunos viven en
  `non-free`). No instales varios ICD incompatibles a la vez: `hashcat -I`
  debe listar el dispositivo correcto.
- En la **Pi Zero 2 W no hay GPU utilizable** por hashcat: el cracking es
  siempre por CPU y el rendimiento WPA (`-m 22000`) es **limitado** (del orden
  de cientos a pocos miles de hashes por segundo según perfil y dispositivo).
  Un diccionario grande con reglas puede tardar horas o días.
- La opción **Forzar (`--force`)** del paso Avanzado solo debe activarse si
  hashcat falla al inicializar el backend; puede inestabilizar el driver.
- La app lee la temperatura del SoC desde `thermal_zone0` mediante
  `ISystemInfoService`. Avisa a 75 °C y, si la auto-pausa está activada
  (desactivada por defecto), pausa al umbral configurado (80 °C por defecto)
  con `SIGSTOP` y ofrece **Reanudar** (`SIGCONT`).

**Diagnóstico de ICD OpenCL (sin dispositivos en `hashcat -I`).** Si
`hashcat -I` responde `No devices found/left.`, el backend no tiene ningún ICD
cargado: no es un fallo del wizard. Comprueba primero qué ve el sistema:

```bash
clinfo -l        # plataformas y dispositivos OpenCL visibles
ls /etc/OpenCL/vendors/   # ICDs registrados
hashcat -I       # debe mostrar "Backend Device ID"
```

Instala el ICD según el fabricante y vuelve a ejecutar `clinfo -l`:

- **CPU / Raspberry Pi**: `pocl-opencl-icd` (ICD `pocl.icd`; lo instala el
  script de aprovisionamiento).
- **AMD**: `mesa-opencl-icd` (Rusticl; suele necesitar `clinfo` para
  diagnosticar) o el runtime propietario `rocm-opencl-runtime`. Tener solo
  PoCL no habilita una GPU AMD.
- **NVIDIA**: el driver propietario incluye su ICD OpenCL; si usas el driver
  libre Nouveau no habrá dispositivo OpenCL y `clinfo -l` saldrá vacío.
- **Intel**: `intel-opencl-icd` (en algunos Debian vive en `non-free`).

Evita mezclar ICDs incompatibles. `clinfo -l` debe listar al menos un
dispositivo y `hashcat -I` debe mostrar `Backend Device ID`; en ese momento el
paso **Dispositivo** ofrece **Reintentar detección** sin reiniciar el wizard.

**Diccionarios y espacio en disco.** La app escanea `/usr/share/wordlists`,
`/usr/share/hashcat` y `/opt/dry_devil/wordlists` (hasta 2 niveles, 200
diccionarios y 2 GB por archivo `.txt`). También copia el diccionario incluido
`dd_common.txt` a `<appSupport>/dry_devil/hashcat/resources/wordlists/` y lo
muestra como origen **Incluido**. Los diccionarios del sistema se referencian
por ruta, no se copian. Antes de instalar wordlists grandes (varios GB),
comprueba el espacio libre de la tarjeta SD; hashcat escribe restore, potfile y
resultados en el directorio del trabajo.

**Reglas.** Las cinco reglas propias (`dd_basic`, `dd_years`, `dd_ssid_suffix`,
`dd_leet`, `dd_combo`) vienen dentro del bundle en `assets/hashcat/rules/` y se
copian a `<appSupport>/dry_devil/hashcat/resources/rules/` al iniciar un job.
No hay que instalar reglas del sistema.

**Artefactos del job.** Cada trabajo vive en
`<appSupport>/dry_devil/hashcat/jobs/<safeId>/` con `restore`,
`hashcat.potfile`, `found.txt`, `ssid_candidates.txt` (solo diccionario SSID) y
`hashcat.log`. El potfile y `found.txt` contienen contraseñas en claro: el
directorio es privado y la UI las muestra enmascaradas salvo que el operador
pida verlas. Los jobs se conservan 30 días desde su última actividad y el
historial carga como máximo 50.

La captura de handshakes ofrece tres backends: **HCX 6.x** y **HCX 7.x**
(`hcxdumptool` + `hcxpcapngtool`) y **airmon** (`airmon-ng` + `airodump-ng`).
`hcxpcapngtool` (paquete `hcxtools`) es opcional: si está, convierte a
`.22000`; si falta, airmon conserva el `.cap`. `airmon-ng` y `airodump-ng`
vienen en `aircrack-ng`. La app detecta los
backends instalados y solo muestra esos. Usa además `stdbuf` (paquete
`coreutils`, ya presente en Raspberry Pi OS) para recibir la salida de
`hcxdumptool`/`airodump-ng` línea a línea. Se recomienda compilar
hcxdumptool/hcxpcapngtool 7.x desde upstream; la app detecta la versión en
runtime y también soporta el 6.x de los repositorios.

La tarjeta **Software requerido** del Home detecta Nmap, Hashcat e `iw`;
`hcxdumptool` y `hcxpcapngtool` se muestran como **opcionales**. Ofrece
**Instalar software faltante** para los requeridos. La instalación ejecuta `apt-get update` y
`apt-get install -y --no-install-recommends` con los paquetes que falten;
requiere root y conexión a Internet. Si la app no corre como root intenta
`sudo -n`. Para hcxdumptool 7.x compilado desde upstream, usa la instalación
manual de esta sección.

> La tarjeta sigue mostrando **Nmap** entre los requeridos (es el binario del
> módulo interactivo), aunque el `.deb` lo declare en `Recommends` y Bettercap
> funcione sin él. Es una discrepancia conocida entre la UI y el empaquetado.

Si usas NetworkManager, instala `nmcli` (paquete `network-manager`). La app
detiene NetworkManager y wpa_supplicant mientras usa el adaptador
(`systemctl stop`), los vuelve a arrancar desde **Reconectar WiFi** (junto con
`avahi-daemon` para mDNS) y usa `nmcli` para liberar/reconectar la interfaz. Si
`nmcli` o `systemctl` no están, esas operaciones son best-effort y no bloquean
la captura. **Mientras dure una búsqueda o captura la red del dispositivo puede
quedar desconectada**; es intencionado para que la herramienta de captura
(`hcxdumptool` o `airmon-ng` + `airodump-ng`) tenga acceso exclusivo.

### hcxdumptool 7.x (opcional, recomendado)

Compila e instala las dos herramientas emparejadas (las versiones deben
coincidir):

```bash
git clone https://github.com/ZerBea/hcxdumptool.git
cd hcxdumptool && make && sudo make install

git clone https://github.com/ZerBea/hcxtools.git
cd hcxtools && make && sudo make install
```

El módulo ejecuta `hcxdumptool -v`, `hcxpcapngtool -v` y `which airmon-ng` /
`which airodump-ng` al arrancar. `hcxpcapngtool` es opcional; airmon funciona
sin él. Si detecta hcxdumptool 7.x usa
`--rcascan=active`, `--rds` y `--rds=4`; si detecta 6.x usa `--do_rcascan` y
`--enable_status`. El backend se elige en el paso **Adaptador** y no se
persiste; si solo está airmon, la app no necesita `hcxdumptool`.

La app las invoca a través de `IProcessRunner` (`integrations/process/`), así
que la UI no acopla su presencia; cada feature debe documentar sus dependencias
binarias en `docs/features/<feature>/flow.md`.

En el dispositivo la app corre como root, así que `nmap` se ejecuta directamente.
En un portátil de desarrollo con usuario normal, la feature Nmap antepone
`sudo -n`; si sudo requiere contraseña, el escaneo falla con un mensaje en la
consola. Ver `docs/features/nmap/flow.md`.

## OpenVAS (opcional)

El módulo **Vulnerabilidades** puede usar OpenVAS además de Nmap NSE. El
servidor Greenbone corre **fuera de la app**, en un host de laboratorio; Dry
Devil solo consume el **bridge HTTP** en el puerto `9391`.

### Requisitos del servidor

| Recurso | Recomendado |
|---|---|
| RAM | **8 GB** (los feeds, Postgres y `openvasd` no caben en 512 MB) |
| Disco | **20–40 GB** para feeds, base de datos y reportes |
| Software | Docker Engine + plugin Compose v2 |

- **La Pi Zero 2 W no soporta el servidor local**: úsala solo como cliente y
  apunta el endpoint a un servidor remoto de la LAN.
- El compose no incluye GSA/nginx. **No hay UI web ni `127.0.0.1:9392`**: la
  única superficie es el bridge en `0.0.0.0:9391`.
- El **primer arranque** descarga feeds y tarda **20–45 min**. Hasta que
  termine, los scans responden `409 feeds_not_ready`; la UI lo muestra como
  *feeds sincronizando*.
- El bridge **no tiene autenticación ni TLS**. Debe escucharse solo en la LAN
  de laboratorio, con firewall si hace falta; **nunca** lo publiques a
  Internet. No se guardan secretos en la app: el password GMP vive en el
  `.env` del servidor.

### Comandos

```bash
docker compose -f deploy/openvas/openvas-docker-compose.yaml \
  --env-file deploy/openvas/.env up -d
docker compose -f deploy/openvas/openvas-docker-compose.yaml ps
curl -s http://<ip-del-servidor>:9391/health
```

Después, en **Ajustes → OpenVAS**, pulsa **Descubrir** o elige el servidor
manual y guárdalo. Ver [`deploy/openvas/README.md`](../deploy/openvas/README.md)
para volúmenes, tags, seguridad y diagnóstico.

## Bettercap

El módulo Bettercap usa un proceso hijo real (`bettercap`) con su API REST y
WebSocket en loopback. La app **no arranca el motor al abrir el panel**: el
operador debe pulsar el icono de reproducción de la cabecera.

### Requisitos

- `bettercap` **>= 2.30** en `PATH`.
- La app debe correr como **root** (ADR 0003) para `net.recon`, `net.probe`,
  `arp.spoof`, `arp.ban`, `net.sniff` y los proxies.
- Una interfaz con IPv4. El panel lista las interfaces detectadas con `ip`.

El paquete `.deb` declara `bettercap` en `Suggests` (no en `Depends`) para no
romper instalaciones mínimas sin repositorio de Bettercap. `nmap` también está
en `Suggests`; el módulo funciona sin él (solo se pierde la ayuda opcional de
descubrimiento). Comprueba el estado con:

```bash
which bettercap
bettercap -version
id -u
```

Si falta, instálalo desde la tarjeta **Software requerido** del Home o con:

```bash
sudo apt-get update
sudo apt-get install -y --no-install-recommends bettercap
```

### Arranque y parada

El motor se lanza como:

```text
bettercap -no-colors -no-history -iface <iface> -caplet <caplet-temporal>
```

El caplet se escribe en `/tmp/dd_bettercap_<pid>_<rand>/engine.cap` con
permisos `0600` (directorio `0700`) y contiene usuario/contraseña efímeros de la
API en `127.0.0.1`; se borra al parar. La app nunca usa `kill -9`: envía
`SIGINT` y espera el cierre ordenado.

El servicio systemd incluye:

```ini
ExecStop=-/usr/bin/pkill -INT -x bettercap
ExecStopPost=-/usr/bin/pkill -INT -x bettercap
```

para que un reinicio del servicio no deje un motor huérfano. Si el proceso muere
de forma inesperada, el panel pasa a estado `Motor perdido` y muestra el aviso
de restauración ARP.

### Red y restauración

- Las técnicas de ataque requieren una red propia o autorizada; el inicio se
  hace desde la pantalla de ataques con el chevron `>` de la cabecera. **ARP
  ban corta la conectividad** de los objetivos mientras esté activo.
- Al detener el plan se ejecutan los `off` en orden inverso y
  `arp.spoof off` **o** `arp.ban off` antes de apagar `net.probe`/`net.recon`.
- Si la restauración falla, la UI muestra un aviso persistente
  `Restauración ARP pendiente/fallida`. Cierra el motor, detén procesos
  `bettercap` y, si hace falta, reinicia la red del equipo.
- Los eventos se exportan solo si el operador lo activa, a
  `/var/log/dry_devil/bettercap/<runId>.jsonl` (directorio `0750`, archivo
  `0600`, tope 5 MiB). Las capturas `.pcap` quedan en
  `/var/log/dry_devil/bettercap/capture-<runId>.pcap`.

### Diagnóstico

| Síntoma | Revisar |
|---|---|
| `No se encontró bettercap` | `which bettercap`, `bettercap -version`. |
| `Se requiere root` | `id -u` debe devolver `0`. |
| `Motor huérfano` | `pgrep -x bettercap`; la app intenta `pkill -INT` una vez. |
| No hay interfaces | `ip -o -4 addr show`. |
| El motor no responde | `journalctl -u dry_devil`, eventos `bettercap.*`, caplet en `/tmp`. |

Ver [`docs/features/bettercap/flow.md`](features/bettercap/flow.md) y
[`data-model.md`](features/bettercap/data-model.md).
