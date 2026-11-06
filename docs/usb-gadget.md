# Conectar la Raspberry Pi al portátil por USB

Guía para usar el puerto **USB (OTG)** de la Pi Zero 2 W como enlace de red
directo contra un portátil (o un móvil Android con adaptador OTG), sin depender
del Wi-Fi.

Ventajas frente a la LAN:

- Latencia de **~0,2 ms** (frente a 10–200 ms por Wi-Fi).
- **~27 MB/s (≈218 Mbps)** medidos con `ssh` sobre el enlace.
- IP fija y predecible: siempre la misma, aunque cambie la red del operador.

> Medido en este repositorio el 2026-11-03 con Raspberry Pi OS 64-bit
> (`6.18.50+rpt-rpi-v8`) y un portátil Linux. La parte Android queda como
> *runbook* hasta verificarla en un dispositivo concreto.

## Cómo se ven los dos extremos

| Extremo | Rol USB | Interfaz | IP |
|---|---|---|---|
| Portátil / móvil | **host** | `enx02dddddddd02` (Linux) | `10.42.0.2/24` |
| Raspberry Pi | **dispositivo** (gadget) | `usb0` | `10.42.0.1/24` |

La Pi **nunca** aparece en `lsusb` de sí misma: el rol de dispositivo consiste
en emular una placa de red (`g_ether`) que el host enumera como
`2e8a:0013 Raspberry Pi USB Gadget` y atiende con el driver `cdc_ether`.

```mermaid
flowchart LR
  subgraph PC["Portátil / Android (host USB)"]
    H["enx02dddddddd02<br/>10.42.0.2/24"]
  end
  subgraph PI["Raspberry Pi Zero 2 W (dispositivo)"]
    U["usb0<br/>10.42.0.1/24"]
    F["g_ether<br/>(usb_f_rndis / usb_f_ecm)"]
  end
  H -- "cable micro-USB de datos" --> F --> U
```

## Requisitos de hardware

1. **Cable micro-USB de datos**, no de solo carga. Si el mismo cable monta un
   Kindle o un móvil, sirve.
2. Enchufar en el **puerto del medio** de la Zero 2 W, el rotulado **USB**.
   El de fuera es **PWR IN** y solo lleva corriente: por ahí el host no verá
   nada nunca.
3. La Pi puede alimentarse por ese mismo cable; no hace falta el segundo
   puerto, pero si el host tiene poco puerto USB conviene alimentarla aparte.

## Parte 1 — Portátil Linux

### 1.1 Pi: habilitar el gadget

> **Vía recomendada:** no edites estos ficheros a mano. En la Pi, abrí
> **Ajustes → Puerto único USB** y elegí **Gadget**, o
> ejecutá `sudo dry-devil-data-port gadget`. El cambio se aplica al reiniciar;
> el script nunca reinicia solo y avisa con `reboot_required`. El modo **Host**
> es el inverso y **quita** `g_ether` (ver escenario B). Detalle:
> [`features/data-port/overview.md`](features/data-port/overview.md).

En `/boot/firmware/config.txt`:

```ini
dtoverlay=dwc2,dr_mode=peripheral
```

En `/boot/firmware/cmdline.txt` (**una sola línea**), añadir `modules-load` y
fijar las MACs para que el nombre de la interfaz del host no cambie en cada
arranque:

```text
... rootwait modules-load=dwc2,g_ether quiet splash ... g_ether.dev_addr=02:dd:dd:dd:dd:01 g_ether.host_addr=02:dd:dd:dd:dd:02
```

`g_ether` genera una MAC aleatoria por arranque; sin estos parámetros el host
renombra la interfaz (`enx<mac>`) cada vez y el perfil de red deja de coincidir.

### 1.2 Pi: IP fija fuera de NetworkManager

NetworkManager ignora `usb0` por defecto (`DEVTYPE=gadget`). **No se lo asignes a
NM**: el módulo de handshake detiene `NetworkManager` y `wpa_supplicant` antes de
poner la tarjeta en modo monitor (`_releaseInterface` en
`lib/modules/handshake/repositories/handshake/handshake_repository.dart`), y
`airmon-ng check kill` hace lo mismo. Si NM gestiona `usb0`, al pararse retira la
IP y **el SSH por USB se cae justo durante la captura**.

La solución es una unidad systemd que no dependa de NM:

```bash
sudo tee /usr/local/sbin/usb0-static-up >/dev/null <<'EOF'
#!/bin/sh
# g_ether crea usb0 en el arranque; espera por si tarda y le pone la IP fija.
for _ in $(seq 1 60); do
  [ -e /sys/class/net/usb0 ] && break
  sleep 0.5
done
[ -e /sys/class/net/usb0 ] || exit 1
/usr/sbin/ip link set usb0 up
/usr/sbin/ip addr replace 10.42.0.1/24 dev usb0
EOF
sudo chmod 755 /usr/local/sbin/usb0-static-up

sudo tee /etc/systemd/system/usb0-static.service >/dev/null <<'EOF'
[Unit]
Description=IP fija en usb0 (enlace USB gadget)
After=network-pre.target
Before=network.target
Wants=network-pre.target

[Service]
Type=oneshot
RemainAfterExit=yes
ExecStart=/usr/local/sbin/usb0-static-up
ExecStop=/usr/sbin/ip addr flush dev usb0

[Install]
WantedBy=multi-user.target
EOF
sudo systemctl daemon-reload
sudo systemctl enable --now usb0-static
```

Si en algún momento se configuró `usb0` con NetworkManager, hay que retirarlo
para que NM no la reclame ni le borre la IP al detenerse:

```bash
sudo nmcli con delete usb-gadget 2>/dev/null
sudo rm -f /etc/NetworkManager/conf.d/99-usb-gadget.conf
sudo systemctl reload NetworkManager
sudo reboot
```

Comprobación: `systemctl status usb0-static` debe quedar `active (exited)` y
`ip -br addr show usb0` mostrar `10.42.0.1/24`.

`ip addr replace` solo crea la ruta conectada `10.42.0.0/24`; no añade puerta de
enlace por defecto, así que no desvía la salida a Internet del host.

### 1.3 Portátil: perfil de red

Con la Pi ya conectada, el host crea `enx02dddddddd02` (nombre estable gracias a
las MACs fijas). Configurarlo sin DHCP:

```bash
nmcli con add type ethernet con-name pi-usb ifname enx02dddddddd02 \
  ipv4.method manual ipv4.addresses 10.42.0.2/24 \
  ipv4.never-default yes ipv6.method disabled connection.autoconnect yes
nmcli con mod pi-usb connection.autoconnect-priority 50
```

Si en el equipo ya existe un perfil automático (*Wired connection 1*) que
captura el dispositivo, desactivarlo para que no gane la carrera:

```bash
nmcli con mod "Wired connection 1" connection.autoconnect no
```

> Alternativa sin NetworkManager: `sudo ip addr add 10.42.0.2/24 dev usb0 && sudo ip link set usb0 up`.

### 1.4 SSH

`~/.ssh/config`:

```sshconfig
Host faci-pi-zero-usb
    HostName 10.42.0.1
    User faci
    IdentityFile ~/.ssh/id_ed25519
    IdentitiesOnly yes
```

La primera conexión pide aceptar la clave del host. Su fingerprint es el mismo
que el de la Pi por Wi-Fi:

```bash
ssh-keyscan -t ed25519 10.42.0.1 2>/dev/null | ssh-keygen -lf -
```

### 1.5 Verificación

| Comprobación | Comando | Resultado esperado |
|---|---|---|
| El host enumera la Pi | `lsusb \| grep 2e8a` | `2e8a:0013 Raspberry Pi USB Gadget` |
| Driver y clase | `lsusb -t \| grep cdc_ether` | `Class=Communications` + `Class=CDC Data`, `Driver=cdc_ether` |
| Nombre de interfaz | `ip -br addr show enx02dddddddd02` | `UP 10.42.0.2/24` |
| Enlace (ambos lados) | `cat /sys/class/net/<if>/carrier` | `1` |
| Ping al portátil | `ping -c 3 10.42.0.1` | 0 % perdidos, < 1 ms |
| SSH | `ssh faci-pi-zero-usb 'ip -br addr show usb0'` | `usb0 UP 10.42.0.1/24` |
| Ping inverso | `ssh faci-pi-zero-usb 'ping -c 3 10.42.0.2'` | 0 % perdidos |
| Rendimiento | `ssh faci-pi-zero-usb 'dd if=/dev/zero bs=1M count=100 2>/dev/null' \| wc -c` | 100 MB en ~4 s |

En la Pi, el equivalente a `lsusb` es comprobar el controlador en modo
periférico:

```bash
ls /sys/class/udc          # 3f980000.usb
cat /sys/class/net/usb0/address
```

### 1.6 Uso con los scripts de despliegue

```bash
RASPI_HOST=faci@10.42.0.1 ./scripts/redeploy_raspi.sh
RASPI_HOST=faci@10.42.0.1 ./scripts/copy_and_install_in_raspi.sh
```

La Wi-Fi sigue disponible como respaldo (`faci@faci-pi-zero.local`), así que un
fallo del USB no deja la Pi inaccesible.

## Capturas en modo monitor (airmon-ng / hcxdumptool)

**Sí, el cable sirve para seguir controlando la Pi durante un escaneo.** `usb0`
es una interfaz virtual del gadget, independiente de `wlan0`: cuando
`airmon-ng start wlan0` crea `wlan0mon` (o `hcxdumptool` abre la tarjeta), el
enlace USB no se toca y el SSH sigue vivo aunque la Pi pierda toda la Wi-Fi.

Lo que sí hay que tener en cuenta:

| Efecto de la captura | Impacto en el enlace USB | Mitigación |
|---|---|---|
| `_releaseInterface` detiene `NetworkManager` y `wpa_supplicant` | si NM gestiona `usb0`, se pierde la IP | IP aplicada por `usb0-static.service` (sección 1.2) |
| `airmon-ng check kill` mata procesos de red del sistema | el host conserva su `dhclient`; la Pi no necesita DHCP para `usb0` | usar IPs estáticas en ambos extremos |
| `avahi-daemon` puede quedar detenido | `.local` deja de resolver durante la captura | usar `10.42.0.1` / alias `faci-pi-zero-usb` |
| `wlan0` pasa a monitor y pierde la IP | el SSH por Wi-Fi muere (comportamiento esperado) | es justo lo que resuelve el cable |

Comprobación en caliente (con `sudo` interactivo, `ssh -t` si hace falta):

```bash
# En otra terminal, durante la captura
ssh faci-pi-zero-usb 'ip -br addr show usb0; systemctl is-active NetworkManager'
# usb0  UP  10.42.0.1/24
# inactive        ← NM parado, el USB sigue en pie
```

Para ensayar sin lanzar un escaneo real:

```bash
ssh -t faci-pi-zero-usb 'sudo systemctl stop NetworkManager; ip -br addr show usb0; sudo systemctl start NetworkManager'
```

La sesión SSH no debe cortarse: eso demuestra que el enlace no depende de NM.

> El ancho de banda del gadget (~27 MB/s) sobra para la consola. Los ficheros de
> captura conviene copiarlos al terminar (`scp` por USB es ~10× más rápido que
> por Wi-Fi).

## Parte 2 — Android

Hay dos escenarios. El **A** reutiliza tal cual la configuración de la Parte 1
(la Pi sigue siendo el dispositivo). El **B** es excluyente con ella, porque
`dr_mode=peripheral` deja el puerto de la Pi en modo dispositivo y hay que
cambiarlo para que la Pi actúe de host.

### Escenario A — el móvil es el host (recomendado)

Es el mismo caso que el portátil: la Pi sigue siendo el gadget y no hay que
tocar nada en ella.

1. Adaptador **OTG** para el móvil (micro-USB macho → USB-A hembra, o el
   adaptador USB-C OTG correspondiente) y cable micro-USB de datos a la Pi.
2. El móvil debe soportar **Ethernet USB como host**. Muchos lo hacen; el
   soporte depende de la ROM (kernel con `cdc_ether`/`rndis_host`).
3. En el móvil: **Ajustes → Red e Internet → Ethernet**. Si aparece una interfaz
   con IP link-local (`169.254.x.x`), configurar IP estática:
   - IP `10.42.0.2`, máscara `/24`, puerta de enlace vacía (o `10.42.0.1`).
   - La Pi **no** sirve DHCP por defecto: si la ROM no permite IP estática, el
     móvil se queda en link-local sin ruta a `10.42.0.1`. En ese caso instalá
     `dnsmasq` en la Pi (ver *DHCP opcional* más abajo) y dejá el móvil en
     automático.
4. Verificar desde el móvil (Termux con `openssh`):
   `ping 10.42.0.1` y `ssh faci@10.42.0.1`.

> Pendiente de verificar en el móvil del operador: si no aparece la sección
> *Ethernet* al conectar el OTG, la ROM no expone el adaptador como host;
> usar el escenario B o Wi-Fi.

### Escenario B — el móvil comparte Internet por USB (tethering)

La Pi pasa a ser **host** y el móvil gadget. Sirve para dar Internet a la Pi sin
Wi-Fi, a costa de perder el enlace de gestión por USB.

1. Cambiar el modo del controlador en `/boot/firmware/config.txt`:

   ```ini
   dtoverlay=dwc2,dr_mode=otg
   ```

   y **quitar** `modules-load=dwc2,g_ether` de `cmdline.txt` (si no, `g_ether`
   reclama el controlador y no se activa el modo host).

2. Reiniciar y conectar el móvil al puerto **USB** de la Pi (con adaptador OTG
   si el móvil es USB-C y el cable micro-USB).
3. Activar **Anclaje a red por USB** en el móvil. La Pi recibe una interfaz
   nueva (`usb0`/`enx…`) con DHCP del móvil (típicamente `192.168.42.x`).
4. Verificar: `ip -br addr`, `ping -c1 8.8.8.8`.

Para volver al modo de gestión por USB, restaurar `dr_mode=peripheral` y
`modules-load=dwc2,g_ether`.

### DHCP opcional en la Pi

Si no querés IPs estáticas en el host (útil con Android o portátiles de
terceros), `dnsmasq` puede servir DHCP solo en `usb0`:

```bash
sudo apt-get install -y dnsmasq
sudo tee /etc/dnsmasq.d/usb0.conf >/dev/null <<'EOF'
interface=usb0
bind-interfaces
dhcp-range=10.42.0.50,10.42.0.150,12h
dhcp-option=3
EOF
sudo systemctl restart dnsmasq
```

`dhcp-option=3` anuncia "sin puerta de enlace" para no desviar la ruta por
defecto del host.

## Troubleshooting

| Síntoma | Causa probable | Acción |
|---|---|---|
| `lsusb` del host no muestra `2e8a:0013` y no hay eventos USB | puerto PWR IN o cable solo-carga | probar el otro puerto y un cable que dé datos |
| `lsusb` no lo ve y `/sys/class/udc` está vacío en la Pi | falta el overlay `dwc2` o no se reinició | revisar `config.txt`, `lsmod \| grep g_ether`, reiniciar |
| `lsusb` lo ve, pero no aparece interfaz en el host | driver `cdc_ether` no cargado | `sudo modprobe cdc_ether`; revisar `dmesg` |
| Interfaz presente con `carrier 0` en ambos lados | `usb0`/`enx…` está DOWN | `sudo ip link set usb0 up` (el gadget solo anuncia el enlace al subir) |
| El host se queda en `getting IP configuration` | hay un perfil DHCP automático activo | desactivar *Wired connection 1* y activar el perfil estático |
| El nombre de la interfaz cambia en cada arranque | `g_ether` con MAC aleatoria | fijar `g_ether.dev_addr`/`host_addr` y `update-initramfs -u` si hiciera falta |
| `ssh` falla con `Host key verification failed` | falta la entrada en `known_hosts` | `ssh -o StrictHostKeyChecking=accept-new 10.42.0.1` tras verificar el fingerprint |
| El USB rompe la salida a Internet del portátil | el perfil del host añade puerta de enlace | `nmcli con mod pi-usb ipv4.never-default yes` |
| El SSH por USB se corta al iniciar una captura | `usb0` gestionada por NetworkManager y NM se detiene | pasar `usb0` a `usb0-static.service` (sección 1.2) |
| `faci-pi-zero.local` deja de resolver durante la captura | `avahi-daemon` detenido por `airmon-ng check kill` | usar `10.42.0.1` / `faci-pi-zero-usb`, no el nombre `.local` |
| Tras la captura el host queda sin IP | NM se rearmó con otro perfil | revisar `nmcli con show --active` y reactivar `pi-usb` |

## Seguridad

- El enlace **no tiene autenticación**: cualquiera con acceso físico al cable
  está en `10.42.0.0/24`. La autenticación es SSH; no expongas servicios sin
  contraseña por `usb0`.
- Mantené `ufw`/nftables cerrado en `usb0`; abrí solo el 22 si hace falta.
- El gadget no enruta ni hace NAT: es un cable, no un router.

## Revertir

```bash
# En la Pi
sudo systemctl disable --now usb0-static
sudo rm -f /etc/systemd/system/usb0-static.service /usr/local/sbin/usb0-static-up
sudo systemctl daemon-reload
sudo nmcli con delete usb-gadget 2>/dev/null
sudo rm -f /etc/NetworkManager/conf.d/99-usb-gadget.conf
sudo sed -i '/dtoverlay=dwc2,dr_mode=peripheral/d' /boot/firmware/config.txt
sudo sed -i 's/ modules-load=dwc2,g_ether//; s/ g_ether\.dev_addr=[^ ]*//; s/ g_ether\.host_addr=[^ ]*//' \
  /boot/firmware/cmdline.txt
sudo reboot

# En el portátil
nmcli con delete pi-usb
```

## Referencias

- [`docs/provisioning.md`](provisioning.md) — aprovisionamiento completo desde
  una imagen limpia.
- [`docs/deployment.md`](deployment.md) — build e instalación del `.deb`.
- [`docs/debugging-raspi.md`](debugging-raspi.md) — SSH, túneles y depuración.
