#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
#
# rollback.sh — restaura el firmware/driver originales de la Pi Zero 2 W.
#
# Se instala como /usr/local/sbin/dd-nexmon-rollback. Lo llama el timer
# dd-nexmon-rollback.timer a los 10 minutos del arranque si no se confirmó la
# instalación, o se ejecuta a mano:
#
#   sudo /usr/local/sbin/dd-nexmon-rollback --force
#
# Restaura el backup de /root/dd-nexmon-backup-current, quita el driver DKMS y
# reinicia. Si no hay backup, intenta recrear los symlinks stock conocidos y,
# si tampoco hay firmware base, aborta sin dejar el sistema a medias.

set -Eeuo pipefail

export PATH="/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin:${PATH:-}"

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
DD_CONFIG="${DD_CONFIG:-/etc/dd-nexmon.conf}"

if [[ -r "${SCRIPT_DIR}/lib.sh" ]]; then
  # shellcheck source=lib.sh
  source "${SCRIPT_DIR}/lib.sh"
else
  if [[ -r "${DD_CONFIG}" ]]; then
    # shellcheck disable=SC1090
    source "${DD_CONFIG}"
  fi

  say() { printf '\n== %s ==\n' "$*"; }
  info() { printf '→ %s\n' "$*"; }
  warn() { printf '⚠ %s\n' "$*" >&2; }
  die() { printf '✗ %s\n' "$*" >&2; exit 1; }
  require_root() { [[ "${EUID}" -eq 0 ]] || die "ejecutá este script con sudo/root"; }

  detect_user() {
    local candidate home
    if [[ -n "${DD_USER:-}" ]]; then
      candidate="${DD_USER}"
    elif [[ -n "${SUDO_USER:-}" ]]; then
      candidate="${SUDO_USER}"
    else
      candidate="$(getent passwd 2>/dev/null \
        | awk -F: '$3 >= 1000 && $3 != 65534 && first == "" { first = $1 } END { print first }' \
        || true)"
    fi
    [[ -n "${candidate}" ]] \
      || die "no se pudo detectar el usuario; definí DD_USER en ${DD_CONFIG}"
    DD_USER="${candidate}"
    home="$(getent passwd "${DD_USER}" 2>/dev/null | awk -F: 'NR == 1 { print $6 }' || true)"
    DD_HOME="${home:-/home/${DD_USER}}"
    DD_CAPTURE_DIR="${DD_CAPTURE_DIR:-${DD_HOME}/captures}"
    export DD_USER DD_HOME DD_CAPTURE_DIR
  }

  detect_user
fi

[[ -n "${DD_HOME:-}" ]] || detect_user
DD_CAPTURE_DIR="${DD_CAPTURE_DIR:-${DD_HOME}/captures}"

require_root

FORCE=0
for arg in "$@"; do
  case "${arg}" in
    --force) FORCE=1 ;;
    -h|--help)
      cat <<'EOF'
Uso: dd-nexmon-rollback [--force]

  --force  Hace el rollback aunque exista /root/dd-nexmon-ok (confirmación).

Restaura firmware/driver stock desde /root/dd-nexmon-backup-current, quita el
driver brcmfmac-nexmon por DKMS y reinicia la Raspberry Pi.
EOF
      exit 0
      ;;
    *) die "opción desconocida: ${arg}" ;;
  esac
done

CONFIRM="/root/dd-nexmon-ok"
CURRENT="/root/dd-nexmon-backup-current"
FW_DIR="/lib/firmware/brcm"
KERNEL="$(uname -r)"

if [[ -e "${CONFIRM}" && "${FORCE}" -eq 0 ]]; then
  info "Instalación confirmada (${CONFIRM}); no se hace rollback"
  exit 0
fi

say "Rollback Nexmon"
systemctl disable --now dd-nexmon-autotest.service >/dev/null 2>&1 || true
systemctl disable --now dd-nexmon-rollback.timer >/dev/null 2>&1 || true

BACKUP="$(cat "${CURRENT}" 2>/dev/null || true)"
echo "Backup: ${BACKUP:-<no encontrado>}"

STOCK_ONLY=0
# Un backup vacío es tan inútil como no tenerlo: no restaura nada.
if [[ -z "${BACKUP}" || ! -d "${BACKUP}/firmware" ]] \
   || [[ -z "$(find "${BACKUP}/firmware" -mindepth 1 -maxdepth 1 -print -quit 2>/dev/null)" ]]; then
  warn "No hay backup de firmware utilizable."
  STOCK_OK=0
  for chip in 43430 43436s; do
    if [[ -e "${FW_DIR}/${chip}-sdio.bin" && -e "${FW_DIR}/${chip}-sdio.txt" ]]; then
      STOCK_OK=1
    fi
  done
  if [[ ${STOCK_OK} -ne 1 ]]; then
    die "no hay backup ni firmware stock conocido en ${FW_DIR}; reinstalá firmware-brcm80211 (apt-get install --reinstall firmware-brcm80211) y volvé a intentar. No se tocó nada."
  fi
  STOCK_ONLY=1
  warn "Se recrearán los symlinks stock conocidos; reinstalá firmware-brcm80211 para recuperar CLM y archivos originales."
fi

# Quitar la variante Nexmon y los symlinks de CLM model-specific/generic.
rm -f "${FW_DIR}"/*.nexmon*
rm -f \
  "${FW_DIR}/brcmfmac43430-sdio.raspberrypi,model-zero-2-w.clm_blob" \
  "${FW_DIR}/brcmfmac43436s-sdio.raspberrypi,model-zero-2-w.clm_blob" \
  "${FW_DIR}/brcmfmac43430-sdio.clm_blob" \
  "${FW_DIR}/brcmfmac43436s-sdio.clm_blob"

if [[ ${STOCK_ONLY} -eq 0 ]]; then
  shopt -s nullglob
  for f in "${BACKUP}/firmware"/*; do
    case "${f}" in
      *.target) continue ;;
    esac
    cp -a "${f}" "${FW_DIR}/"
  done
  shopt -u nullglob
  info "Firmware restaurado desde ${BACKUP}/firmware"
else
  # Sin backup: apuntar los nombres model-specific a los archivos genéricos
  # que siguen instalados por el paquete de firmware.
  for chip in 43430 43436s; do
    if [[ -e "${FW_DIR}/${chip}-sdio.bin" ]]; then
      ln -sfn "${chip}-sdio.bin" \
        "${FW_DIR}/${chip}-sdio.raspberrypi,model-zero-2-w.bin"
    fi
    if [[ -e "${FW_DIR}/${chip}-sdio.txt" ]]; then
      ln -sfn "${chip}-sdio.txt" \
        "${FW_DIR}/${chip}-sdio.raspberrypi,model-zero-2-w.txt"
    fi
  done
  warn "Symlinks stock recreados sin CLM; el WiFi debe volver, pero sin los archivos originales completos."
fi

# Quitar el driver DKMS. El módulo original sigue en el kernel y vuelve al
# reiniciar.
export DEBIAN_FRONTEND=noninteractive
dpkg -r brcmfmac-nexmon-dkms >/dev/null 2>&1 \
  || warn "dpkg -r brcmfmac-nexmon-dkms falló; se continúa con el rollback"
rm -f "/lib/modules/${KERNEL}/updates/dkms/brcmfmac.ko"*
depmod -a "${KERNEL}" >/dev/null 2>&1 || true

rm -f "${CONFIRM}"

echo
echo "Rollback aplicado. Reiniciando para cargar el brcmfmac original..."
echo "Si algo falla, revisá 'dd-nexmon-verify' tras el arranque."
sync
sleep 5
reboot
