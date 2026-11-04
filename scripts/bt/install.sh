#!/usr/bin/env bash
#
# Instala la terminal Bluetooth propia de Dry Devil en la Raspberry Pi.
#
#   sudo ./scripts/bt/install.sh                     # usuario actual (SUDO_USER)
#   sudo BTSHELL_USER=faci ./scripts/bt/install.sh   # usuario explícito
#   sudo ./scripts/bt/install.sh --channel=2
#   sudo ./scripts/bt/install.sh --uninstall
#
# Deja:
#   /usr/local/sbin/dry-devil-btshell              daemon (RFCOMM + pty)
#   /etc/systemd/system/dry-devil-btshell.service  unit
#   /etc/systemd/system/bluetooth.service.d/compat.conf
#                                                  (necesario para `sdptool add SP`
#                                                  en BlueZ >= 5.66)
#
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"

BIN=/usr/local/sbin/dry-devil-btshell
UNIT=/etc/systemd/system/dry-devil-btshell.service
UNIT_NAME=dry-devil-btshell.service
COMPAT_DIR=/etc/systemd/system/bluetooth.service.d
COMPAT_CONF="${COMPAT_DIR}/compat.conf"
LEGACY_UNIT=bt-console.service

CHANNEL=1
USER_NAME="${BTSHELL_USER:-${SUDO_USER:-}}"
UNINSTALL=0

info() { printf '→ %s\n' "$*"; }
warn() { printf '⚠ %s\n' "$*" >&2; }
die() { printf '✗ %s\n' "$*" >&2; exit 1; }

usage() {
  awk 'NR > 1 && /^#/ { sub(/^# ?/, ""); print; next } NR > 1 { exit }' "${BASH_SOURCE[0]}"
  exit 0
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --channel=*) CHANNEL="${1#*=}" ;;
    --user=*) USER_NAME="${1#*=}" ;;
    --uninstall) UNINSTALL=1 ;;
    -h | --help) usage ;;
    *) die "opción desconocida: $1 (ver --help)" ;;
  esac
  shift
done

[[ ${EUID} -eq 0 ]] || exec sudo -E "${BASH_SOURCE[0]}" "$@"

if [[ ${UNINSTALL} -eq 1 ]]; then
  systemctl disable --now "${UNIT_NAME}" 2>/dev/null || true
  rm -f "${UNIT}" "${BIN}"
  systemctl daemon-reload
  info "desinstalado (el drop-in --compat y el pareo se conservan)"
  exit 0
fi

[[ -n "${USER_NAME}" ]] || die "no pude inferir el usuario; usá BTSHELL_USER=<usuario>"
id -u "${USER_NAME}" >/dev/null 2>&1 || die "el usuario ${USER_NAME} no existe"
command -v python3 >/dev/null 2>&1 || die "falta python3"
command -v sdptool >/dev/null 2>&1 || die "falta bluez (sdptool)"

# 1. Daemon
info "instalando ${BIN}"
install -m 0755 "${SCRIPT_DIR}/btshell.py" "${BIN}"

# 2. BlueZ: sdptool necesita el modo compat para registrar SPP
if [[ ! -f "${COMPAT_CONF}" ]]; then
  info "habilitando bluetoothd --compat (registro SDP de ${USER_NAME})"
  mkdir -p "${COMPAT_DIR}"
  cat >"${COMPAT_CONF}" <<'EOF'
[Service]
# BlueZ >= 5.66 no permite `sdptool add` sin compat: lo necesita el registro
# SDP del perfil Serial Port (canal 1) que usa la terminal por Bluetooth.
ExecStart=
ExecStart=/usr/libexec/bluetooth/bluetoothd --compat
EOF
  NEED_BT_RESTART=1
else
  NEED_BT_RESTART=0
fi

# 3. Unit
info "instalando ${UNIT}"
sed -e "s/@USER@/${USER_NAME}/g" -e "s/@CHANNEL@/${CHANNEL}/g" \
  "${SCRIPT_DIR}/dry-devil-btshell.service.in" >"${UNIT}"

# 4. Limpieza del intento anterior (rfcomm watch + agetty)
if systemctl cat "${LEGACY_UNIT}" >/dev/null 2>&1; then
  warn "desactivando ${LEGACY_UNIT} (ocupa el canal RFCOMM)"
  systemctl disable --now "${LEGACY_UNIT}" 2>/dev/null || true
fi

systemctl daemon-reload
if [[ ${NEED_BT_RESTART} -eq 1 ]]; then
  systemctl restart bluetooth
  sleep 2
fi

systemctl enable "${UNIT_NAME}"
# `enable --now` no reinicia una unit ya activa: el proceso seguiría con el
# código viejo en memoria. Forzamos restart para aplicar el binario nuevo.
if systemctl is-active --quiet "${UNIT_NAME}"; then
  systemctl restart "${UNIT_NAME}"
else
  systemctl start "${UNIT_NAME}"
fi
sleep 1

if ! systemctl is-active --quiet "${UNIT_NAME}"; then
  systemctl status "${UNIT_NAME}" --no-pager || true
  die "${UNIT_NAME} no arrancó"
fi

info "activo: $(systemctl is-active "${UNIT_NAME}") — usuario ${USER_NAME}, canal ${CHANNEL}"
info "log: journalctl -u ${UNIT_NAME} -f"
info "emparejá el teléfono y conectá la app al perfil Serial Port"
