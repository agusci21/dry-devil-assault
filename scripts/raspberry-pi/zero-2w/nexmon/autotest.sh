#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
#
# autotest.sh — autotest de Nexmon que corre systemd tras el reinicio.
#
# Se instala como /usr/local/sbin/dd-nexmon-autotest (lo hace install.sh o
# ssh-autotest.sh). No se ejecuta a mano: lo programa ssh-autotest.sh.
#
# Hace:
#   1. Verifica driver, versión cargada, DKMS, firmware en dmesg y que la PHY
#      anuncie el modo monitor.
#   2. Espera a wlan0 (máx. 60 s) para que SSH esté disponible.
#   3. Captura 20 s con /usr/local/sbin/dd-monitor.
#   4. Espera la reconexión de wlan0 (máx. 120 s) y verifica SSH.
#   5. Escribe PASS/FAIL en $DD_HOME/nexmon-autotest.result y el detalle en
#      $DD_HOME/nexmon-autotest.log.
#   6. Si PASS: confirma con /root/dd-nexmon-ok y desactiva el rollback.
#      Si FAIL: deja el timer de rollback de 10 minutos.

set -Eeuo pipefail

export PATH="/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin:${PATH:-}"

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
DD_CONFIG="${DD_CONFIG:-/etc/dd-nexmon.conf}"

# En el repo hay lib.sh; instalado en /usr/local/sbin no existe y se usa el
# bloque autónomo de abajo.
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

LOG="${DD_HOME}/nexmon-autotest.log"
RESULT="${DD_HOME}/nexmon-autotest.result"
DONE="/root/dd-nexmon-autotest.done"

require_root

mkdir -p "${DD_HOME}" 2>/dev/null || true
[[ -d "${DD_HOME}" ]] || die "no existe el home del usuario ${DD_USER}: ${DD_HOME}"

touch "${DONE}"
systemctl disable dd-nexmon-autotest.service >/dev/null 2>&1 || true

exec > >(tee -a "${LOG}") 2>&1
trap 'chown "${DD_USER}" "${LOG}" "${RESULT}" 2>/dev/null || true' EXIT

echo
echo "===== Autotest Nexmon: $(date -Is) ====="
tr '\0' '\n' </proc/device-tree/model 2>/dev/null || true
echo
uname -a
echo

wait_connected() {
  local timeout="${1:-120}"
  local i
  for ((i = 0; i < timeout; i++)); do
    if nmcli -t -f GENERAL.STATE device show wlan0 2>/dev/null | grep -q connected; then
      return 0
    fi
    sleep 1
  done
  return 1
}

echo "== Esperando wlan0 (máx. 60 s) =="
PRE_CONNECTED=0
if wait_connected 60; then
  PRE_CONNECTED=1
  echo "wlan0 conectado."
else
  echo "AVISO: wlan0 no conectó en 60 s; se prueba monitor igual."
fi

echo
echo "== Driver =="
modinfo -n brcmfmac 2>&1 || true
modinfo brcmfmac 2>/dev/null | grep -E '^(filename|version):' || true
echo "version cargada: $(cat /sys/module/brcmfmac/version 2>/dev/null || echo '<no disponible>')"
dkms status 2>&1 || true

echo
echo "== Firmware (dmesg) =="
dmesg 2>/dev/null | grep -iE 'brcmfmac|brcmf_fw|cyfmac|4343' | tail -40 || true

echo
echo "== Modos de la PHY =="
iw phy 2>&1 | grep -A14 -i 'Supported interface modes' || true

MONITOR_OK=0
if iw phy 2>/dev/null | grep -qE '^\s*\* monitor'; then
  MONITOR_OK=1
fi

echo
echo "== Interfaces antes de la captura =="
iw dev 2>&1 || true

CAPTURE_OK=0
PCAP=""
if [[ ${MONITOR_OK} -eq 1 ]]; then
  echo
  echo "== Captura monitor (20 s) =="
  # INVOCATION_ID lo aporta systemd, pero se fuerza por si se ejecuta fuera.
  if DD_ALLOW_DISCONNECT=1 /usr/local/sbin/dd-monitor 20; then
    CAPTURE_OK=1
  fi
  PCAP="$(ls -t "${DD_CAPTURE_DIR}"/monitor-*.pcap 2>/dev/null | head -1 || true)"
else
  echo "ERROR: la PHY no anuncia monitor; no se intenta captura."
fi

echo
echo "== Esperando reconexión de wlan0 (máx. 120 s) =="
RECONNECTED=0
if wait_connected 120; then
  RECONNECTED=1
  echo "wlan0 reconectado."
else
  echo "ERROR: wlan0 no reconectó."
fi

SSH_OK=0
if systemctl is-active --quiet ssh 2>/dev/null \
   || systemctl is-active --quiet sshd 2>/dev/null \
   || ss -ltn 2>/dev/null | grep -qE ':22[[:space:]]'; then
  SSH_OK=1
  echo "Servicio SSH activo."
else
  echo "ERROR: el servicio SSH no está activo."
fi

PCAP_BYTES=0
if [[ -n "${PCAP}" && -f "${PCAP}" ]]; then
  PCAP_BYTES="$(stat -c '%s' "${PCAP}" 2>/dev/null || echo 0)"
fi

echo
echo "== Interfaces después de la captura =="
iw dev 2>&1 || true
nmcli -t -f DEVICE,TYPE,STATE,CONNECTION device status 2>&1 || true

PASS=0
if [[ ${MONITOR_OK} -eq 1 && ${CAPTURE_OK} -eq 1 && ${RECONNECTED} -eq 1 && ${SSH_OK} -eq 1 ]]; then
  PASS=1
fi

{
  echo "RESULT: $([[ ${PASS} -eq 1 ]] && echo PASS || echo FAIL)"
  echo "timestamp: $(date -Is)"
  echo "monitor_advertised: $([[ ${MONITOR_OK} -eq 1 ]] && echo yes || echo no)"
  echo "capture_completed: $([[ ${CAPTURE_OK} -eq 1 ]] && echo yes || echo no)"
  echo "wlan0_reconnected: $([[ ${RECONNECTED} -eq 1 ]] && echo yes || echo no)"
  echo "ssh_service_active: $([[ ${SSH_OK} -eq 1 ]] && echo yes || echo no)"
  echo "wlan0_connected_before_test: $([[ ${PRE_CONNECTED} -eq 1 ]] && echo yes || echo no)"
  echo "pcap: ${PCAP:-<none>}"
  echo "pcap_bytes: ${PCAP_BYTES}"
  if [[ -n "${PCAP}" && -f "${PCAP}" ]]; then
    echo "pcap_first_frames:"
    tcpdump -r "${PCAP}" -nn 2>/dev/null | head -5 || true
  fi
  echo "log: ${LOG}"
} >"${RESULT}"

echo
cat "${RESULT}"

if [[ ${PASS} -eq 1 ]]; then
  if touch /root/dd-nexmon-ok \
     && systemctl disable --now dd-nexmon-rollback.timer >/dev/null 2>&1; then
    echo
    echo "RESULTADO: PASS. Instalación confirmada; rollback desactivado."
  else
    echo
    echo "RESULTADO: PASS, pero no se pudo confirmar/desactivar el rollback."
    echo "confirm: failed" >>"${RESULT}"
  fi
else
  echo
  echo "RESULTADO: FAIL. El rollback automático restaurará el driver/firmware"
  echo "original a los 10 minutos del arranque (si no se confirmó antes)."
fi
