#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
#
# setup_dry_devil.sh — instala Dry Devil y, SOLO en una Raspberry Pi, deja el
# equipo listo como kiosco (pantalla SPI, arranque gráfico, gadget USB).
#
# En un portátil / PC instala únicamente la app: no toca systemd, ni el
# arranque, ni la red, ni `/boot`.
#
# Uso:
#   sudo ./scripts/raspberry-pi/setup_dry_devil.sh [opciones] [ruta-al-.deb]
#
# Opciones:
#   --app-only        instalar solo la app (no configurar kiosco)
#   --pi              forzar la configuración de Raspberry Pi
#   --no-tools        no instalar nmap/aircrack-ng/hashcat/...
#   --no-lcd          no activar dtoverlay=waveshare35a
#   --no-usb-gadget   no configurar el puerto USB como gadget
#   --dry-run         mostrar el plan sin aplicar cambios
#   -h, --help        esta ayuda
#
# Sin `ruta-al-.deb` se usa el más reciente de `dist/` para la arquitectura
# actual (`dpkg --print-architecture`).
#
# Los cambios de `/boot`, `/etc/systemd/system.conf` y el target por defecto
# requieren reiniciar. El script no reinicia por su cuenta.

set -euo pipefail

DRY_RUN=0
MODE="auto"          # auto | pi | app
WITH_TOOLS=1
WITH_LCD=1
WITH_GADGET=1
DEB=""

usage() {
  awk 'NR==1{next} /^# SPDX/{next} /^#/{sub(/^# ?/,""); print; next} {exit}' "$0"
}

log() { printf '%s\n' "==> $*"; }
run() {
  if [ "$DRY_RUN" -eq 1 ]; then
    printf '[dry-run] %s\n' "$*"
  else
    "$@"
  fi
}

while [ $# -gt 0 ]; do
  case "$1" in
    --app-only) MODE="app" ;;
    --pi) MODE="pi" ;;
    --no-tools) WITH_TOOLS=0 ;;
    --no-lcd) WITH_LCD=0 ;;
    --no-usb-gadget) WITH_GADGET=0 ;;
    --dry-run) DRY_RUN=1 ;;
    -h|--help) usage; exit 0 ;;
    -*) echo "opción desconocida: $1" >&2; usage; exit 2 ;;
    *) DEB="$1" ;;
  esac
  shift
done

if [ "$DRY_RUN" -eq 0 ] && [ "$(id -u)" -ne 0 ]; then
  echo "ejecutá con sudo: sudo $0 $*" >&2
  exit 1
fi

# ---------------------------------------------------------------- detección --
is_pi() {
  [ -r /proc/device-tree/model ] &&
    tr -d '\0' </proc/device-tree/model | grep -qi 'raspberry pi'
}

if [ "$MODE" = "auto" ]; then
  if is_pi; then MODE="pi"; else MODE="app"; fi
fi

# ------------------------------------------------------------------- el .deb --
find_deb() {
  local arch
  arch=$(dpkg --print-architecture 2>/dev/null || echo arm64)
  if [ -n "$DEB" ]; then
    [ -f "$DEB" ] || { echo "no existe el .deb: $DEB" >&2; exit 1; }
    case "$DEB" in
      */*) ;;
      *) DEB="./$DEB" ;;
    esac
    printf '%s\n' "$DEB"
    return
  fi
  local found
  found=$(ls -t dist/dry_devil_*_"${arch}".deb 2>/dev/null | head -n1 || true)
  if [ -z "$found" ]; then
    echo "no encontré dist/dry_devil_*_${arch}.deb" >&2
    echo "compilalo con ./scripts/buildx.sh o pasá la ruta del .deb" >&2
    exit 1
  fi
  printf '%s\n' "$found"
}

DEB=$(find_deb)
log "paquete: $DEB"

# ------------------------------------------------------------------- helpers --
BACKUP_SUFFIX=".dry-devil.bak"

backup_once() {
  local f="$1"
  [ -e "$f" ] || return 0
  if [ ! -e "${f}${BACKUP_SUFFIX}" ]; then
    run cp -a "$f" "${f}${BACKUP_SUFFIX}"
  fi
}

add_cfg_line() {
  local file="$1" line="$2"
  if grep -qxF -- "$line" "$file"; then
    log "config.txt ya tiene: $line"
  else
    backup_once "$file"
    if [ "$DRY_RUN" -eq 1 ]; then
      printf '[dry-run] añadir a %s: %s\n' "$file" "$line"
    else
      printf '%s\n' "$line" >>"$file"
      log "config.txt + $line"
    fi
  fi
}

add_cmdline_token() {
  local file="$1" tok="$2"
  if grep -qF -- "$tok" "$file"; then
    log "cmdline.txt ya tiene: $tok"
  else
    backup_once "$file"
    if [ "$DRY_RUN" -eq 1 ]; then
      printf '[dry-run] añadir a %s: %s\n' "$file" "$tok"
    else
      sed -i "1 s|\$| $tok|" "$file"
      log "cmdline.txt + $tok"
    fi
  fi
}

# ---------------------------------------------------------------------- app --
log "instalando la app"
run apt-get install -y "$DEB"

if [ "$MODE" = "app" ]; then
  cat <<'EOF'

Listo: solo se instaló la aplicación. No se modificó el arranque, systemd,
la red ni /boot.

  - Lanzar: menú de aplicaciones → "Dry Devil" (como tu usuario)
  - Datos:  ~/.local/share/dry_devil  (o root: /root/.local/share/dry_devil)
  - Logs:   solo si la lanzás con la consola /debug activada

Para el modo kiosco en una Raspberry Pi: sudo scripts/raspberry-pi/setup_dry_devil.sh --pi
EOF
  exit 0
fi

# ---------------------------------------------------------- Raspberry Pi ----
log "configurando Raspberry Pi (kiosco)"

if [ "$WITH_TOOLS" -eq 1 ]; then
  log "instalando herramientas de auditoría"
  run apt-get install -y nmap aircrack-ng hashcat pocl-opencl-icd hcxtools
fi

CFG=/boot/firmware/config.txt
CMDLINE=/boot/firmware/cmdline.txt
[ -f "$CFG" ] || CFG=/boot/config.txt
[ -f "$CMDLINE" ] || CMDLINE=/boot/cmdline.txt

if [ "$WITH_LCD" -eq 1 ]; then
  add_cfg_line "$CFG" 'dtoverlay=waveshare35a:rotate=90'
  add_cmdline_token "$CMDLINE" 'fbcon=map:10'
  add_cmdline_token "$CMDLINE" 'fbcon=font:ProFont6x11'
fi
if [ "$WITH_GADGET" -eq 1 ]; then
  add_cfg_line "$CFG" 'dtoverlay=dwc2,dr_mode=peripheral'

  # cmdline.txt debe quedar en una sola línea.
  if [ "$(wc -l <"$CMDLINE")" -gt 1 ]; then
    backup_once "$CMDLINE"
    if [ "$DRY_RUN" -eq 1 ]; then
      printf '[dry-run] %s tiene varias líneas: dejar solo la primera\n' "$CMDLINE"
    else
      sed -i '2,$d' "$CMDLINE"
      log "cmdline.txt: eliminadas líneas extra"
    fi
  fi

  add_cmdline_token "$CMDLINE" 'modules-load=dwc2,g_ether'
  add_cmdline_token "$CMDLINE" 'g_ether.dev_addr=02:dd:dd:dd:dd:01'
  add_cmdline_token "$CMDLINE" 'g_ether.host_addr=02:dd:dd:dd:dd:02'
fi

# lightdm espera /dev/dri (no existe sin KMS) y pierde 90 s por arranque.
# Si el valor ya existe descomentado en 90 s, también hay que corregirlo: si no,
# el escritorio tarda ~100 s y el panel se queda en consola todo ese tiempo.
SYS_CONF=/etc/systemd/system.conf
current_device_timeout="$(sed -n 's/^DefaultDeviceTimeoutSec=\([0-9]\+\)s.*/\1/p' "$SYS_CONF" 2>/dev/null | tail -n1)"
if [ -n "$current_device_timeout" ] && [ "$current_device_timeout" -le 10 ] 2>/dev/null; then
  log "systemd ya tiene DefaultDeviceTimeoutSec=${current_device_timeout}s"
else
  backup_once "$SYS_CONF"
  if [ "$DRY_RUN" -eq 1 ]; then
    printf '[dry-run] %s: DefaultDeviceTimeoutSec=10s\n' "$SYS_CONF"
  else
    sed -i 's/^#\?DefaultDeviceTimeoutSec=.*/DefaultDeviceTimeoutSec=10s/' "$SYS_CONF"
    log "systemd: DefaultDeviceTimeoutSec=10s"
  fi
  run systemctl daemon-reexec
fi

# La Pi arranca siempre con escritorio: sin uso el screensaver apaga la
# pantalla y un toque la enciende; nunca vuelve a un TTY.
run systemctl set-default graphical.target

KIOSK=/usr/local/sbin/dry-devil-kiosk
if [ -x "$KIOSK" ]; then
  run "$KIOSK" on
  if [ "$DRY_RUN" -eq 0 ]; then
    if [ ! -e /etc/dry_devil/kiosk ] || ! systemctl is-enabled display-autostart.timer >/dev/null 2>&1; then
      log "error: el kiosco no quedó configurado (/etc/dry_devil/kiosk o display-autostart.timer)"
      exit 1
    fi
  else
    printf '[dry-run] verificar /etc/dry_devil/kiosk y display-autostart.timer\n'
  fi
else
  log "aviso: dry-devil-kiosk no está; el .deb debería instalarlo"
fi

FIELD=/usr/local/sbin/dry-devil-field
if [ -x "$FIELD" ]; then
  run "$FIELD" prepare
  if [ "$DRY_RUN" -eq 0 ]; then
    API_TOKEN="$("$FIELD" token 2>/dev/null || true)"
    if [ -n "$API_TOKEN" ]; then
      log "token de la API por WiFi (SECRETO, guardalo): $API_TOKEN"
      log "URL: http://<ip-de-la-pi>:8766  (o https://<ip>:8767 si activás TLS)"
    fi
  fi
else
  log "aviso: dry-devil-field no está; se omite la preparación de campo"
fi

cat <<'EOF'

Listo. Reiniciá para aplicar los cambios de arranque:

  sudo reboot

Después:
  journalctl -u display-autostart -b -f   # apagado/encendido de pantalla
  dry-devil-kiosk status                  # estado del kiosco
  dry-devil-field status                  # Bluetooth, terminal, control, pareo
  systemctl status dry_devil              # app del kiosco

La API por WiFi queda activa y el token se imprime arriba. El primer arranque
abre una ventana de pareo Bluetooth de 300 s (DRY_DEVIL_PAIRING_SECONDS).
La Pi arranca siempre con escritorio; tras CONFIRM_SECONDS sin toques la
pantalla se apaga y un toque la vuelve a encender.
EOF
