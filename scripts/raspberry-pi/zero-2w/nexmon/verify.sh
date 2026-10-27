#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
#
# verify.sh — diagnóstico de solo lectura de la instalación Nexmon.
#
# Se instala como /usr/local/sbin/dd-nexmon-verify y también se puede correr
# desde el repo. No cambia nada.
#
# Uso:
#   sudo ./verify.sh
#   sudo /usr/local/sbin/dd-nexmon-verify
#
# Algunas secciones (dmesg, dkms) necesitan sudo; sin root se muestran igual,
# pero pueden faltar datos.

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

if [[ "${EUID}" -ne 0 ]]; then
  warn "se recomienda sudo: dmesg, dkms y systemctl pueden dar datos incompletos"
fi

say "Modelo / kernel / SO / uptime"
if [[ -r /proc/device-tree/model ]]; then
  tr '\0' '\n' </proc/device-tree/model 2>/dev/null || true
  echo
fi
uname -a
grep -E '^(PRETTY_NAME|VERSION_ID|VERSION_CODENAME)=' /etc/os-release 2>/dev/null || true
uptime 2>/dev/null || true

echo
echo "== Driver =="
if command -v modinfo >/dev/null 2>&1; then
  echo "modinfo -n brcmfmac: $(modinfo -n brcmfmac 2>/dev/null || echo '<no disponible>')"
  modinfo brcmfmac 2>&1 | grep -E '^(filename|version|description):' || true
else
  echo "modinfo no instalado"
fi
echo "-- módulo cargado --"
echo "version: $(cat /sys/module/brcmfmac/version 2>/dev/null || echo '<no disponible>')"
echo "-- dkms --"
if command -v dkms >/dev/null 2>&1; then
  dkms status 2>&1 || true
else
  echo "dkms no instalado"
fi

echo
echo "== Firmware cargado (dmesg) =="
dmesg 2>/dev/null | grep -iE 'brcmfmac|brcmf_fw|cyfmac|4343' | tail -30 || true

echo
echo "== Interfaces =="
iw dev 2>&1 || true

echo
echo "== Modos soportados por la PHY =="
iw phy 2>&1 | grep -A12 -i 'Supported interface modes' || true

echo
echo "== Symlinks de firmware =="
for f in \
  /lib/firmware/brcm/brcmfmac43430-sdio.raspberrypi,model-zero-2-w.bin \
  /lib/firmware/brcm/brcmfmac43430-sdio.raspberrypi,model-zero-2-w.txt \
  /lib/firmware/brcm/brcmfmac43430-sdio.raspberrypi,model-zero-2-w.clm_blob \
  /lib/firmware/brcm/brcmfmac43436s-sdio.raspberrypi,model-zero-2-w.bin \
  /lib/firmware/brcm/brcmfmac43436s-sdio.raspberrypi,model-zero-2-w.txt \
  /lib/firmware/brcm/brcmfmac43436s-sdio.raspberrypi,model-zero-2-w.clm_blob; do
  printf '%-80s -> ' "${f}"
  readlink -f "${f}" 2>/dev/null || echo "(no existe)"
done
echo "-- variantes nexmon --"
ls -l /lib/firmware/brcm/*.nexmon* 2>/dev/null || echo "(ninguna)"

echo
echo "== Timer de rollback =="
systemctl is-enabled dd-nexmon-rollback.timer 2>&1 || true
systemctl is-active dd-nexmon-rollback.timer 2>&1 || true
if [[ -e /root/dd-nexmon-ok ]]; then
  echo "Confirmado: /root/dd-nexmon-ok existe"
else
  echo "NO confirmado: /root/dd-nexmon-ok no existe"
fi

echo
echo "== Autotest =="
systemctl is-enabled dd-nexmon-autotest.service 2>&1 || true
systemctl is-active dd-nexmon-autotest.service 2>&1 || true

echo
echo "== Capturas (${DD_CAPTURE_DIR}) =="
ls -lh "${DD_CAPTURE_DIR}" 2>/dev/null || echo "(sin capturas)"

echo
echo "== Último autotest =="
if [[ -f "${DD_HOME}/nexmon-autotest.result" ]]; then
  echo "-- ${DD_HOME}/nexmon-autotest.result --"
  cat "${DD_HOME}/nexmon-autotest.result"
else
  echo "sin ${DD_HOME}/nexmon-autotest.result"
fi
if [[ -f "${DD_HOME}/nexmon-autotest.log" ]]; then
  echo "-- últimas 20 líneas de ${DD_HOME}/nexmon-autotest.log --"
  tail -20 "${DD_HOME}/nexmon-autotest.log" || true
else
  echo "sin ${DD_HOME}/nexmon-autotest.log"
fi
