<!-- SPDX-License-Identifier: AGPL-3.0-or-later -->

# WiFi interna en modo monitor (Nexmon) — Raspberry Pi Zero 2 W

Toolkit de desarrollo para habilitar **modo monitor** en la WiFi interna de una
Raspberry Pi Zero 2 W con Raspberry Pi OS 64-bit (Debian 13). Instala un driver
`brcmfmac` parcheado por Nexmon y un firmware aislado, prueba la instalación de
forma autónoma y deja un rollback automático si el WiFi no vuelve.

> ⚠️ **Solo para auditorías autorizadas.** Usar modo monitor o inyección contra
> redes ajenas sin permiso escrito es ilegal. Dry Devil es una herramienta de
> auditoría de seguridad; este toolkit sigue la misma regla.

- **Licencia:** AGPL-3.0-or-later, igual que el resto de Dry Devil. Los scripts
  llevan `SPDX-License-Identifier: AGPL-3.0-or-later` en su cabecera.
- **No forma parte del build de la app.** Son scripts de administración para la
  Pi; Flutter, `lib/`, `pubspec.yaml` y `packaging/` no los compilan ni los
  empaquetan.

## 1. Qué es y qué no es

**Sí hace:**

- Compila e instala `brcmfmac-nexmon` 6.18.39.3 por DKMS para el kernel actual.
- Instala el firmware Nexmon 7.45.41.46 como una **variante aislada**, sin
  reemplazar el firmware stock que queda en disco.
- Deja los symlinks de la Zero 2 W apuntando a esa variante.
- Instala scripts de captura, verificación, autotest y rollback, más un timer
  de seguridad de 10 minutos.
- Puede probar todo el flujo sola: instala, reinicia, captura 20 s, restaura
  NetworkManager y escribe PASS/FAIL.

**No hace:**

- No es un adaptador USB: usa la radio interna Broadcom `BCM43430/1`
  (variante `43436s`).
- No toca la aplicación Dry Devil ni su build.
- No permite estar asociado al AP y en monitor **al mismo tiempo**: hay una
  sola radio. Al activar monitor se corta SSH; por eso existen
  `dd-monitor-launch` y el autotest.
- No instala un SO nuevo ni reemplaza el kernel.
- No versiona binarios de terceros: los descarga con checksum (ver §14).

## 2. Hardware y software probado

| Elemento | Valor verificado |
|---|---|
| Placa | Raspberry Pi Zero 2 W **Rev 1.0** |
| Chip WiFi | Broadcom **BCM43430/1**, variante **43436s** (`boardtype=0x0727`) |
| SO | Raspberry Pi OS **64-bit**, Debian **13.7** (Trixie) |
| Kernel | **6.18.50+rpt-rpi-v8** (aarch64) |
| Driver | `brcmfmac-nexmon` **6.18.39.3** (DKMS), versión cargada `6.18.39-nexmon` |
| Firmware | Kali `firmware-nexmon` **0.2**, binario **7.45.41.46** |
| Firmware stock de referencia | `7.45.96.s1` (`brcmfmac43436s-sdio.bin`) |

El chip es de la familia `43430a1`, pero la variante `43436s` de la Zero 2 W no
anuncia modo monitor con el firmware stock. La combinación que funciona es
firmware Nexmon de 43430 + NVRAM de 43436s + **sin CLM blob**.

### Estado verificado en hardware (2026-10-27)

El autotest terminó en **PASS** en esta unidad:

```text
monitor_advertised: yes
capture_completed: yes
wlan0_reconnected: yes
ssh_service_active: yes
pcap_bytes: 1239324
```

La PHY mostró `* monitor`, el firmware cargó `7.45.41.46` y la captura de 20 s
en el canal 6 produjo tráfico real. El rollback se desactivó automáticamente al
confirmar el PASS.

## 3. El hallazgo: 43430 + NVRAM 43436s + sin CLM

El firmware Nexmon que trae Kali es `cyfmac43430-sdio.bin` (7.45.41.46). Se
instala aislado como:

```text
/lib/firmware/brcm/brcmfmac43436s-sdio.nexmon.bin
```

y los symlinks `brcmfmac43430-sdio.raspberrypi,model-zero-2-w.bin` y
`brcmfmac43436s-sdio.raspberrypi,model-zero-2-w.bin` apuntan a él. La NVRAM se
elige con `--nvram`:

| Pieza | Origen | `boardtype` | Resultado en 43436s |
|---|---|---|---|
| Firmware 43430 Nexmon | Kali `firmware-nexmon` 0.2 | — | Funciona con NVRAM 43436s |
| NVRAM 43436s stock | `/lib/firmware/brcm/brcmfmac43436s-sdio.txt` | `0x0727` | **Combinación probada** (`--nvram=stock`) |
| NVRAM 43436s Kali | `.deb` de Kali | `0x0727` | Alternativa (`--nvram=kali`) |
| NVRAM 43430 | firmware stock 43430 | `0x0726` | **Crashea** el firmware en esta variante |

Además hay que **quitar el CLM blob**. La combinación probada no lleva CLM: el
driver solo avisa que puede tener canales limitados, y el modo monitor funciona.
Un CLM de 43430 en esta variante es otro factor de riesgo de crash.

### Log de fallo (resumen)

Con NVRAM 43430 (`boardtype=0x0726`) en la variante 43436s (`0x0727`) el
firmware arranca y muere. Las líneas relevantes de `dmesg` son del estilo:

```text
brcmfmac: brcmf_fw_alloc_request: using brcm/brcmfmac43430-sdio for chip BCM43430/1
brcmfmac: brcmf_fw_crashed: Firmware has halted or crashed
brcmfmac: brcmf_sdio_checkdied: firmware trap in dongle
brcmfmac: brcmf_sdio_firmware_callback: brcmf_attach failed
```

Si ves `brcmf_fw_crashed` o `firmware trap`, **no insistas con esa NVRAM**:
revisá que los symlinks apunten a `nexmon-stock.txt`/`nexmon-kali.txt` (43436s) y
que no quede un `*.clm_blob` model-specific.

### Log bueno (resumen)

```text
brcmfmac: brcmf_fw_alloc_request: using brcm/brcmfmac43430-sdio for chip BCM43430/1
brcmfmac: brcmf_c_process_clm_blob: no clm_blob available (err=-2), device may have limited channels available
brcmfmac: brcmf_c_preinit_dcmds: Firmware: BCM43430/1 wl0: ... version 7.45.41.46 ...
```

`no clm_blob available` es **esperado y correcto** en esta combinación. Lo que
importa es que aparezca `7.45.41.46` y que **no** aparezca `brcmf_fw_crashed`.

## 4. Requisitos

- Raspberry Pi Zero 2 W (el instalador rechaza otros modelos y kernels
  `rpt-rpi-2712` de Pi 5).
- Raspberry Pi OS 64-bit Debian 13 con el kernel actual en ejecución.
- **Headers del kernel actual**: `/lib/modules/$(uname -r)/build/Makefile`.
  `install.sh` intenta instalarlos con `apt-get install linux-headers-$(uname -r)`;
  si el paquete no existe, instalalos a mano antes de continuar.
- `sudo`/root.
- Internet la primera vez (o los `.deb` ya colocados en `vendor/`).
- Acceso por SSH o TTY local. Para el flujo autónomo, SSH es lo normal.
- Unos **10–20 minutos** para la primera compilación DKMS en la Zero 2 W.

## 5. Inicio rápido

La vía recomendada, que instala, programa el autotest y reinicia:

```bash
cd scripts/raspberry-pi/zero-2w/nexmon
sudo ./test.sh
```

SSH se corta al reiniciar. Esperá **2–4 minutos**, volvé a entrar y leé:

```bash
cat ~/nexmon-autotest.result
cat ~/nexmon-autotest.log
```

La vía manual, sin prueba autónoma:

```bash
cd scripts/raspberry-pi/zero-2w/nexmon
sudo ./install.sh
sudo reboot
# tras el arranque:
sudo ./verify.sh
```

Si usás `sudo ./install.sh --no-reboot`, el driver queda instalado pero no se
carga hasta el próximo arranque.

## 6. Instalación paso a paso

`install.sh` hace, en orden:

1. Valida modelo Zero 2 W, kernel actual y headers.
2. Verifica o descarga los `.deb` con `fetch-deps.sh`.
3. Repara un `dpkg` interrumpido **antes** de configurar nada.
4. Instala `dkms kmod iw rfkill net-tools wireless-tools ethtool aircrack-ng tcpdump`.
5. Hace backup del firmware original en `/root/nexmon-backup-<stamp>/` y deja
   la ruta en `/root/dd-nexmon-backup-current`.
6. Instala el driver por DKMS **solo para el kernel actual** y con un solo job.
7. Instala el firmware Nexmon aislado y los symlinks, y borra los CLM.
8. Instala los scripts de runtime, escribe `/etc/dd-nexmon.conf` y habilita el
   timer de rollback para el próximo arranque.
9. Reinicia (salvo `--no-reboot`).

### Opciones de `install.sh`

```bash
sudo ./install.sh [--nvram=stock|kali] [--no-reboot] [--user=NAME] [--deb-dir=DIR]
```

| Opción | Efecto |
|---|---|
| `--nvram=stock` | Usa la NVRAM 43436s stock. **Por defecto y recomendado.** |
| `--nvram=kali` | Usa la NVRAM 43436s que trae el `.deb` de Kali. En esta imagen es idéntica a la stock; se conserva por completitud. |
| `--no-reboot` | No reinicia al terminar. Hay que reiniciar a mano para cargar el driver. |
| `--user=NAME` | Dueño de capturas y logs. Sin esta opción: `SUDO_USER`, luego el primer usuario UID ≥ 1000. |
| `--deb-dir=DIR` | Directorio con los `.deb` (por defecto `vendor/`). |

El instalador es **idempotente**: si DKMS ya tiene el módulo para el kernel
actual y existe el `.ko`, no recompila. Volver a correrlo con `--nvram=kali`
solo cambia los symlinks de NVRAM.

### Opciones de `test.sh`

```bash
sudo ./test.sh [--nvram=stock|kali] [--user=NAME]
```

`test.sh` se relanza como unidad systemd transitoria
`dd-nexmon-test-<timestamp>` (`Type=oneshot`, `TimeoutStartSec=60min`, sin
`--collect` para que un fallo quede visible). Imprime el nombre de la unidad y:

```bash
journalctl -u dd-nexmon-test-<timestamp> -f
```

Dentro de esa unidad llama a `ssh-autotest.sh`, que ejecuta
`install.sh --no-reboot` y programa el autotest de arranque. El reinicio ocurre
al final de la instalación.

## 7. Prueba autónoma: qué hace y cómo leerla

Secuencia real:

1. `test.sh` lanza la unidad systemd (la compilación no depende de la sesión SSH).
2. `ssh-autotest.sh` instala/verifica driver y firmware, instala
   `/usr/local/sbin/dd-nexmon-autotest`, habilita
   `dd-nexmon-autotest.service`, borra resultados viejos y rota el log a
   `.prev`.
3. La Pi reinicia a los 10 segundos.
4. Al arrancar, el autotest:
   - Espera a que `wlan0` esté conectado (máx. **60 s**).
   - Muestra driver, versión cargada, DKMS, `dmesg` y `iw phy`.
   - Verifica que la PHY anuncie `* monitor`.
   - Pone la WiFi en monitor y captura **20 s** con `dd-monitor 20`.
   - Restaura NetworkManager y espera la reconexión de `wlan0` (máx. **120 s**).
   - Verifica que SSH esté activo.
   - Escribe `PASS`/`FAIL` y el detalle.

Tiempos orientativos:

| Fase | Duración |
|---|---|
| Descarga + compilación DKMS (primera vez) | 10–20 min |
| Reinicio | ~1 min |
| Autotest (espera + captura + reconexión) | 2–4 min |
| Total desde `sudo ./test.sh` | 15–25 min la primera vez |

### Dónde quedan los resultados

```text
$DD_HOME/nexmon-autotest.result   # veredicto y campos
$DD_HOME/nexmon-autotest.log      # log completo (el anterior: .log.prev)
$DD_CAPTURE_DIR/monitor-*.pcap    # captura de 20 s
$DD_CAPTURE_DIR/monitor-*.log     # log de dd-monitor
$DD_CAPTURE_DIR/tcpdump-*.err     # stderr de tcpdump
```

Por defecto `DD_HOME=/home/<usuario>` y `DD_CAPTURE_DIR=$DD_HOME/captures`.
Los archivos se dejan con dueño `DD_USER` (no root) para que los leas sin sudo.

### Cómo interpretar `nexmon-autotest.result`

```text
RESULT: PASS
timestamp: 2026-...
monitor_advertised: yes
capture_completed: yes
wlan0_reconnected: yes
ssh_service_active: yes
wlan0_connected_before_test: yes
pcap: /home/pi/captures/monitor-....pcap
pcap_bytes: 123456
pcap_first_frames:
...
log: /home/pi/nexmon-autotest.log
```

| Campo | Significado |
|---|---|
| `RESULT` | `PASS` solo si **todos** los checks de abajo son `yes`. |
| `monitor_advertised` | `iw phy` lista `* monitor`. Si es `no`, el módulo cargado no es el de DKMS o el firmware no levantó. |
| `capture_completed` | `dd-monitor 20` terminó bien y creó el `.pcap`. |
| `wlan0_reconnected` | NetworkManager volvió a asociar `wlan0` tras la captura. |
| `ssh_service_active` | `ssh`/`sshd` activo o puerto 22 escuchando. |
| `wlan0_connected_before_test` | Había WiFi antes de la prueba; útil para distinguir un fallo de red de un fallo de driver. |
| `pcap` / `pcap_bytes` | Ruta y tamaño de la captura. `0` bytes no invalida el PASS, pero sugiere poco tráfico o canal equivocado. |
| `pcap_first_frames` | Primeras tramas decodificadas con `tcpdump -nn`; sirve para confirmar que hay tráfico real. |

- **PASS:** el autotest confirma con `/root/dd-nexmon-ok` y desactiva
  `dd-nexmon-rollback.timer`. No hay rollback pendiente.
- **FAIL:** el timer de rollback **sigue activo** y a los 10 minutos del
  arranque restaura driver/firmware y reinicia. El log queda guardado.

### Espera de SSH

- Tras `test.sh`, SSH se corta en el reinicio. Esperá **2–4 minutos**.
- Durante la captura manual, SSH se corta mientras la radio está en monitor.
  `dd-monitor-launch` avisa cuándo volver: duración + ~15 s.
- Si no vuelve en **10–12 minutos**, no cortes la energía: el rollback
  automático debería devolver el acceso solo.
- Si tenés pantalla/TTY local o Ethernet USB, podés diagnosticar sin esperar.

## 8. Uso diario: capturas en modo monitor

En SSH, usá siempre el lanzador systemd:

```bash
sudo /usr/local/sbin/dd-monitor-launch 30 6
```

- `30` = segundos de captura (por defecto 30).
- `6` = canal (por defecto, el canal actual del AP; si no se detecta, 6).

El lanzador crea una unidad `dd-monitor-<timestamp>` con
`DD_ALLOW_DISCONNECT=1`, espera a que arranque y te dice cuándo reconectar.
Al terminar, `dd-monitor` restaura `NetworkManager`/`wpa_supplicant` y
reconecta `wlan0`.

Desde el repo, el mismo script:

```bash
sudo ./monitor-launch.sh 30 6
```

En una **TTY local** (`Ctrl+Alt+F2`, `/dev/tty1`, …) podés ver la salida en
vivo:

```bash
sudo /usr/local/sbin/dd-monitor 30 6
# o desde el repo:
sudo ./monitor.sh 30 6
```

`dd-monitor` tiene un **guard de TTY**: si no viene de systemd
(`INVOCATION_ID`) y no se define `DD_ALLOW_DISCONNECT=1`, solo permite ejecución
directa en una TTY local real. En SSH (`/dev/pts/*`) se niega y sugiere
`dd-monitor-launch`, para no cortar la sesión por accidente. La válvula de
escape explícita es:

```bash
sudo DD_ALLOW_DISCONNECT=1 /usr/local/sbin/dd-monitor 30 6
```

**Por qué se corta SSH:** `airmon-ng check kill` detiene NetworkManager,
`wpa_supplicant` y `avahi-daemon`, y la interfaz pasa a monitor. La misma radio
no puede seguir asociada al AP. Al terminar, el `trap EXIT` restaura
NetworkManager, `wpa_supplicant` y `avahi-daemon`; sin Avahi no se resuelve
`faci-pi-zero.local` desde el portátil.

Si usás `airmon-ng` a mano, acordate de restaurar Avahi:

```bash
sudo systemctl start avahi-daemon
```

### Teclado español latinoamericano

Para dejar el teclado en español latinoamericano (Argentina):

```bash
sudo localectl set-x11-keymap latam pc105
sudo localectl set-keymap latam
```

`latam` es la disposición latinoamericana; el locale `es_AR.UTF-8` ya debe estar
configurado. En una sesión gráfica puede hacer falta cerrar y volver a abrir
sesión para que la cambie el compositor.

### Dónde mirar después

```bash
ls -lh ~/captures/
journalctl -u 'dd-monitor-*' -b --no-pager
tcpdump -r ~/captures/monitor-<stamp>.pcap -nn | head
```

`airmon-ng` puede imprimir `command failed: Unknown error 524 (-524)`; es
esperado en esta plataforma y no impide el monitor. Confirmá con `iw dev`.

### Captura, inyección y handshakes: airmon vs hcxdumptool

La vía probada en esta Zero 2 W es **airmon-ng + tcpdump + aireplay-ng**:

```bash
sudo airmon-ng check kill
sudo airmon-ng start wlan0
# airmon-ng crea wlan0mon
sudo aireplay-ng --test wlan0mon
sudo tcpdump -i wlan0mon -w ~/handshake.pcap -nn
```

`aireplay-ng --test wlan0mon` debe terminar en `Injection is working!`.
Para convertir una captura con handshake a hashcat:

```bash
hcxpcapngtool -o ~/handshake.22000 ~/handshake.pcap
```

Para que `hcxpcapngtool` escriba el `.22000` necesitás las tramas EAPOL
completas en el `.pcap`; una captura de beacons sola no alcanza. Conectá o
reconectá un cliente al AP mientras corre `tcpdump`.

`hcxdumptool 6.3.5` usa otra interfaz de línea de comandos:

```bash
# Correcto en 6.3.5: -w, no -o; --rcascan=p, no --do_rcascan.
sudo hcxdumptool -i wlan0 -w ~/captura.pcapng -c 6a --tot=1 \
  --disable_deauthentication --disable_proberequest \
  --disable_association --disable_reassociation
```

Pero en esta combinación `brcmfmac-nexmon` + Zero 2 W, `hcxdumptool` reportó
`0 Packet(s) captured by kernel`, 19 errores y un `.pcapng` de solo 488 bytes
con un ECB EAPOL, sin EPB. `hcxpcapngtool` mostró ANONCE/SNONCE pero **no
escribió un `.22000`**: eso no es un handshake usable. No es un problema de la
radio; `tcpdump` y `aireplay-ng` sí funcionan. Si `hcxdumptool` falla con
`failed to arm interface`, usá la vía `airmon-ng`.

No uses `wlan0mon` con `hcxdumptool`: él quiere administrar la interfaz física
`wlan0`. Tampoco uses `-o`, `--do_rcascan` ni `--enable_status` en 6.3.5.

## 9. Rollback

### Automático (10 minutos)

`install.sh` deja `dd-nexmon-rollback.timer` habilitado con `OnBootSec=10min`.
Si tras el arranque no confirmás que el WiFi funciona, el timer ejecuta
`dd-nexmon-rollback`, restaura el backup y reinicia.

### Confirmación manual (cancelar el timer)

Cuando verificaste que todo anda:

```bash
sudo touch /root/dd-nexmon-ok
sudo systemctl disable --now dd-nexmon-rollback.timer
```

El autotest hace esto solo si el resultado es `PASS`. Si lo hacés a mano, hacé
las dos cosas: el archivo `dd-nexmon-ok` es la confirmación y deshabilitar el
timer evita que se dispare.

### Manual

```bash
sudo /usr/local/sbin/dd-nexmon-rollback --force
```

`--force` hace el rollback **aunque exista** `/root/dd-nexmon-ok`. Sin
`--force`, si la instalación está confirmada, el script no hace nada (no hay
pregunta interactiva). El rollback:

1. Deshabilita `dd-nexmon-autotest.service` y `dd-nexmon-rollback.timer`.
2. Borra `/lib/firmware/brcm/*.nexmon*` y los symlinks CLM model-specific.
3. Restaura el contenido de `/root/nexmon-backup-<stamp>/firmware/`.
4. Quita el paquete `brcmfmac-nexmon-dkms` y el `.ko` de
   `/lib/modules/<kernel>/updates/dkms/`, y ejecuta `depmod`.
5. Reinicia para cargar el `brcmfmac` stock.

**Si no hay backup utilizable**, el script no deja el sistema a medias:
recrea los symlinks stock conocidos si existe firmware genérico
(`brcmfmac43430-sdio.bin/.txt`, `brcmfmac43436s-sdio.bin/.txt`) y avisa que
reinstales `firmware-brcm80211` para recuperar CLM y archivos originales. Si
tampoco hay firmware genérico, aborta **sin tocar nada** con instrucciones.

## 10. Reparación de una instalación a medias

Usalo si se cortó la luz, hubo OOM o reiniciaste durante la compilación:

```bash
sudo ./repair.sh
# y si querés encadenar la prueba (reinicia):
sudo ./repair.sh --test
```

`repair.sh` se relanza como `dd-nexmon-repair-<timestamp>` (oneshot, 60 min, sin
`--collect`). Hace:

1. Detiene `dd-nexmon-autotest.service` y `dd-nexmon-rollback.timer`.
2. Borra `/var/lib/dkms/brcmfmac-nexmon/6.18.39.3` y hace `dkms remove --all`.
3. Si `dpkg --audit` no está vacío, intenta
   `dpkg --remove --force-remove-reinstreq brcmfmac-nexmon-dkms`.
4. Llama a `install.sh --no-reboot` (restringido al kernel actual, un job).
5. No reinicia, salvo con `--test`. Log en `$DD_HOME/nexmon-repair.log`.

### `dpkg` interrumpido

Síntoma:

```text
dpkg was interrupted, you must manually run 'dpkg --configure -a'
```

`install.sh` ya lo detecta y parchea las fuentes antes de `dpkg --configure -a`
para que no compile para `rpt-rpi-2712`. Manualmente:

```bash
sudo dpkg --configure -a
sudo apt-get -f install
sudo dpkg --audit
```

Cuidado: si el paquete a medio configurar es el driver, `dpkg --configure -a`
puede lanzar una compilación DKMS de 10–20 minutos. Si el build quedó corrupto,
es mejor `repair.sh`.

### `dkms`/`modinfo`: command not found

Los scripts exportan `PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin`,
pero tu shell interactiva puede no incluirlo. Instalá las herramientas y
exportá el PATH:

```bash
sudo apt-get install dkms kmod
export PATH="/usr/sbin:/sbin:$PATH"
command -v dkms modinfo
```

### Build doble 2712 + v8

El `.deb` de DKMS intenta compilar para todos los kernels configurados,
incluido `rpt-rpi-2712` (Pi 5). En la Zero 2 W eso duplica el tiempo y puede
terminar en OOM. `driver.sh` lo evita:

- `PROCS_NUM=1` en `dkms.conf`;
- `BUILD_EXCLUSIVE_KERNEL="^<kernel actual>$"`;
- `-j1` en el `Makefile` del fork.

Por eso `install.sh` **nunca** compila para otro kernel. Si ves un build de
`2712`, pará y usá `repair.sh`.

### Reinicio/corte durante la compilación

1. Esperá a que el sistema arranque (el módulo stock sigue disponible).
2. `sudo ./repair.sh` y seguí el log:
   `journalctl -u 'dd-nexmon-repair-*' -f` y `tail -f ~/nexmon-repair.log`.
3. Si `dpkg` quedó bloqueado:
   `sudo dpkg --remove --force-remove-reinstreq brcmfmac-nexmon-dkms` y repetí
   `repair.sh`.

## 11. Verificación

```bash
sudo ./verify.sh
# o, ya instalado:
sudo /usr/local/sbin/dd-nexmon-verify
```

Es de **solo lectura**: no cambia firmware, driver ni timer. Muestra modelo,
kernel, SO, uptime, `modinfo`, versión cargada, `dkms status`, `dmesg`,
`iw dev`, modos de la PHY, symlinks, timer, autotest, capturas y el último
resultado/log.

### Salida esperada

```text
modinfo -n brcmfmac: /lib/modules/6.18.50+rpt-rpi-v8/updates/dkms/brcmfmac.ko.xz
version: 6.18.39-nexmon
brcmfmac-nexmon/6.18.39.3, 6.18.50+rpt-rpi-v8, aarch64: installed
...
Supported interface modes:
         * IBSS
         * managed
         * AP
         * monitor
...
Firmware: BCM43430/1 ... version 7.45.41.46 ...
no clm_blob available ...
```

Checklist:

- `iw phy` incluye `* monitor`.
- `cat /sys/module/brcmfmac/version` = `6.18.39-nexmon`.
- `dmesg` muestra `7.45.41.46` y **no** `brcmf_fw_crashed`/`firmware trap`.
- `modinfo -n brcmfmac` apunta a `/updates/`, no al módulo stock.
- Los symlinks `*zero-2-w*.bin/.txt` apuntan a la variante `nexmon`.
- `systemctl is-enabled dd-nexmon-rollback.timer` = `enabled` si aún no
  confirmaste, o `disabled` tras confirmar.

## 12. Estructura del toolkit

```text
scripts/raspberry-pi/zero-2w/nexmon/
├── README.md              # esta guía
├── .gitignore             # ignora vendor/*.deb y *.part
├── lib.sh                 # helpers, detección de usuario, /etc/dd-nexmon.conf
├── driver.sh              # install_driver DEB KERNEL (DKMS de un solo kernel)
├── fetch-deps.sh          # descarga y verifica los .deb por SHA256
├── install.sh             # instalador principal
├── test.sh                # lanzador de la prueba autónoma (systemd)
├── ssh-autotest.sh        # prepara autotest y reinicia
├── autotest.sh            # test de arranque (se instala como dd-nexmon-autotest)
├── monitor.sh             # captura (se instala como dd-monitor)
├── monitor-launch.sh      # lanzador systemd (se instala como dd-monitor-launch)
├── rollback.sh            # restaura stock (se instala como dd-nexmon-rollback)
├── verify.sh              # diagnóstico (se instala como dd-nexmon-verify)
├── repair.sh              # recuperación de DKMS a medias
└── vendor/
    └── .gitkeep           # los .deb se descargan aquí y no se versionan
```

### Qué se instala en la Pi

| Ruta | Origen / función |
|---|---|
| `/usr/local/sbin/dd-monitor` | `monitor.sh` |
| `/usr/local/sbin/dd-monitor-launch` | `monitor-launch.sh` |
| `/usr/local/sbin/dd-nexmon-rollback` | `rollback.sh` |
| `/usr/local/sbin/dd-nexmon-autotest` | `autotest.sh` |
| `/usr/local/sbin/dd-nexmon-verify` | `verify.sh` |
| `/etc/dd-nexmon.conf` | configuración de usuario/capturas (modo 0644) |
| `/etc/systemd/system/dd-nexmon-rollback.service` | ejecuta el rollback |
| `/etc/systemd/system/dd-nexmon-rollback.timer` | `OnBootSec=10min` |
| `/etc/systemd/system/dd-nexmon-autotest.service` | solo lo crea `test.sh`/`ssh-autotest.sh` |
| `/lib/firmware/brcm/brcmfmac43436s-sdio.nexmon.bin` | firmware Nexmon aislado |
| `/lib/firmware/brcm/brcmfmac43436s-sdio.nexmon-stock.txt` | NVRAM 43436s stock |
| `/lib/firmware/brcm/brcmfmac43436s-sdio.nexmon-kali.txt` | NVRAM 43436s Kali |
| `/root/nexmon-backup-<stamp>/` | backup de firmware y estado previo |
| `/root/dd-nexmon-backup-current` | apunta al backup vigente |
| `/root/dd-nexmon-ok` | confirmación que frena el rollback automático |
| `/root/dd-nexmon-autotest.done` | evita repetir el autotest |

Unidades transitorias (no son archivos permanentes):

- `dd-nexmon-test-<timestamp>` — `test.sh`.
- `dd-nexmon-repair-<timestamp>` — `repair.sh`.
- `dd-monitor-<timestamp>` — `dd-monitor-launch`.

## 13. Configuración `/etc/dd-nexmon.conf`

`install.sh` la escribe con modo `0644`:

```bash
DD_USER='pi'
DD_HOME='/home/pi'
DD_CAPTURE_DIR='/home/pi/captures'
```

Los scripts instalados la leen al arrancar. Prioridad de detección de usuario:

1. `--user=NAME` (argumento);
2. `DD_USER` explícito en el entorno;
3. `SUDO_USER`;
4. primer usuario con UID ≥ 1000 (excluye `nobody`);
5. fallback `faci`.

Para cambiar capturas sin reinstalar, editá `DD_CAPTURE_DIR` y verificá que el
usuario tenga permiso de escritura. No edites `DD_HOME` a un directorio
inexistente: el autotest falla si no existe.

## 14. Dependencias externas (pinned)

`fetch-deps.sh` descarga exactamente estas versiones y verifica su SHA256:

| Recurso | URL | SHA256 |
|---|---|---|
| Driver DKMS | `https://github.com/jayofelony/brcmfmac-nexmon-dkms/releases/download/v6.18.39.3/brcmfmac-nexmon-dkms_6.18.39.3_all.deb` | `3907d99f3b274db80db66c1b1377fac3590fa87c1aeb62620c9079da1e1e9b33` |
| Firmware Kali | `https://http.kali.org/kali/pool/non-free-firmware/f/firmware-nexmon/firmware-nexmon_0.2_all.deb` | `2e0b25cd01df3df877cbf614aaa111c431fc5f0d49ee708e4b99d727dadf008e` |

```bash
./fetch-deps.sh                    # a vendor/
./fetch-deps.sh --dest /tmp/debs   # otro directorio
./fetch-deps.sh --force            # re-descarga aunque el checksum sea válido
```

No requiere root. No sobrescribe archivos válidos. Si no hay red y faltan, el
script imprime la ruta destino, la URL y el SHA256 para que los pongas a mano.

### Por qué no se versionan los `.deb`

- El driver es software libre (GPL/ISC según el archivo) y el firmware es
  **non-free**; el repo es **AGPL-3.0**. Mezclar binarios de terceros con
  licencias distintas complica la distribución y no aporta nada al código
  fuente.
- Son binarios grandes que cambiarían el tamaño del repo y de cada clon.
- La reproducibilidad se garantiza con **URL fija + SHA256**, no con un blob
  opaco: cualquiera puede auditar el checksum y reconstruir el entorno.
- El `.gitignore` del toolkit ignora `/vendor/*.deb` y `/vendor/*.deb.part`;
  `vendor/.gitkeep` conserva el directorio.

`install.sh` verifica los checksums **antes** de usar los paquetes y falla si no
coinciden.

## 15. Troubleshooting amplio

### El firmware crashea (`brcmf_fw_crashed`, `firmware trap`)

- Confirmá que la NVRAM sea de 43436s (`boardtype=0x0727`), no de 43430
  (`0x0726`). Reinstalá con `sudo ./install.sh --nvram=stock` (o `kali`).
- Verificá que **no** quede CLM:

  ```bash
  ls -l /lib/firmware/brcm/*.clm_blob
  ls -l /lib/firmware/brcm/*zero-2-w*
  ```

  Los symlinks `.bin/.txt` deben apuntar a `brcmfmac43436s-sdio.nexmon.bin` y
  `...nexmon-stock.txt`/`...nexmon-kali.txt`; no debe haber `.clm_blob`
  model-specific.
- Si persiste, `sudo ./repair.sh` y, como último recurso,
  `sudo /usr/local/sbin/dd-nexmon-rollback --force`.

### `iw phy` no muestra `* monitor`

1. `cat /sys/module/brcmfmac/version` debe ser `6.18.39-nexmon`.
2. `modinfo -n brcmfmac` debe apuntar a `/lib/modules/.../updates/dkms/`.
3. `dkms status` debe decir `installed` para el kernel actual.
4. Si el módulo es el stock, reiniciá (o `sudo modprobe -r brcmfmac &&
   sudo modprobe brcmfmac` si no está en uso).
5. Revisá `dmesg | grep -i brcmfmac` por un crash de firmware.

### No hay WiFi después del reinicio

- **No cortes la energía**: esperá 10–12 minutos al rollback automático.
- Si tenés TTY local: `sudo /usr/local/sbin/dd-nexmon-verify` y
  `sudo /usr/local/sbin/dd-nexmon-rollback --force`.
- Si tenés Ethernet USB o consola serie, entrá y revisá
  `systemctl status NetworkManager`, `dmesg`, `iw dev`.
- Verificá que no quede CLM y que la NVRAM sea 43436s; `--nvram=kali` usa el
  mismo contenido que la stock en esta imagen, así que no cambia ese factor.
- Si el problema aparece solo con Bluetooth activo, probá
  `dtoverlay=disable-bt` en `/boot/firmware/config.txt` y reiniciá.

### PCAP vacío o muy chico

- Probá canales **1, 6 y 11**: `sudo /usr/local/sbin/dd-monitor-launch 30 1`.
- Confirmá que la interfaz monitor esté `UP`: `iw dev`.
- Mirá `~/captures/tcpdump-<stamp>.err` y el log `monitor-<stamp>.log`.
- Necesitás tráfico real en el canal; un AP idle genera pocas tramas.
- `pcap_bytes: 0` no invalida el PASS del autotest, pero es una señal de alerta.

### SSH se cortó y no vuelve

- Es esperado durante monitor y reinicio. Esperá duración + 15 s (captura) o
  2–4 min (autotest).
- Si lanzaste `dd-monitor` directo desde SSH, el guard debería haberlo evitado;
  usá `dd-monitor-launch`.
- A los 10–12 min el rollback restaura el acceso. Si no, hace falta TTY local,
  Ethernet USB o consola serie.
- No desconectes la alimentación durante una compilación DKMS.

### Rollback

- `--force` es necesario si existe `/root/dd-nexmon-ok`.
- Si no hay backup, el script recrea symlinks stock o aborta sin tocar nada.
- Para recuperar los archivos originales completos:
  `sudo apt-get install --reinstall firmware-brcm80211`.

### `dpkg`/`apt` atascados

```bash
sudo dpkg --audit
sudo dpkg --configure -a
sudo apt-get -f install
```

Si el paquete del driver es el que molesta:

```bash
sudo dpkg --remove --force-remove-reinstreq brcmfmac-nexmon-dkms
sudo dkms remove -m brcmfmac-nexmon -v 6.18.39.3 --all
sudo rm -rf /var/lib/dkms/brcmfmac-nexmon/6.18.39.3
sudo ./repair.sh
```

### Permisos

- `install.sh`, `test.sh`, `repair.sh`, `dd-monitor`, `dd-monitor-launch` y
  `dd-nexmon-rollback` requieren root.
- `fetch-deps.sh` **no** requiere root.
- `verify.sh` se puede correr sin root, pero `dmesg`, `dkms` y `systemctl`
  pueden dar datos incompletos; se recomienda `sudo`.
- Si las capturas quedan con dueño root, revisá `DD_USER`/`DD_CAPTURE_DIR` en
  `/etc/dd-nexmon.conf` y volvé a correr `install.sh`.

### Actualización de kernel

DKMS recompila solo si están los headers nuevos. Si el módulo no carga tras una
actualización:

```bash
sudo apt-get install linux-headers-$(uname -r)
sudo dpkg-reconfigure brcmfmac-nexmon-dkms
# o:
sudo ./repair.sh
```

### Otros modelos / Pi 5

`install.sh` rechaza modelos que no contengan `Zero 2` y kernels
`rpt-rpi-2712`. Este toolkit está atado a la variante 43436s de la Zero 2 W; no
lo fuerces en otra placa.

## 16. Referencias

- Kali Linux — *The Raspberry Pi's Wi-Fi Glow-Up*:
  <https://www.kali.org/blog/raspberry-pi-wi-fi-glow-up/>
- Release del driver `brcmfmac-nexmon-dkms` 6.18.39.3:
  <https://github.com/jayofelony/brcmfmac-nexmon-dkms/releases/tag/v6.18.39.3>
- Repositorio Nexmon (seemoo-lab):
  <https://github.com/seemoo-lab/nexmon>
- Nexmon issue #8 (fork DrSchottky, Pi Zero 2 W):
  <https://github.com/DrSchottky/nexmon/issues/8>
- Nexmon issue #619 — *RPi Zero 2W: needs patch for firmware 7.45.96.s1*:
  <https://github.com/seemoo-lab/nexmon/issues/619>
- Firmware non-free de Raspberry Pi:
  <https://github.com/RPi-Distro/firmware-nonfree>
- Paquete `firmware-nexmon` de Kali:
  <https://http.kali.org/kali/pool/non-free-firmware/f/firmware-nexmon/>

## 17. Nota sobre el build

Este toolkit es **tooling de desarrollo**. No se compila con Flutter, no se
incluye en el `.deb` de la app y no se ejecuta desde la UI. Se copia al repo
para que una Pi borrada se pueda reconstruir de forma reproducible; el único
paso manual es tener red (o dejar los `.deb` en `vendor/`).
