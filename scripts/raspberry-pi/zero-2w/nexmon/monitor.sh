#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
#
# monitor.sh — captura en modo monitor con la WiFi interna de la Pi Zero 2 W.
#
# Se instala como /usr/local/sbin/dd-monitor. Al activar monitor se corta SSH:
# la misma radio no puede estar asociada al AP y en monitor a la vez. Por eso
# lo normal es lanzarlo con dd-monitor-launch, que lo ejecuta como unidad
# systemd independiente y, al terminar, restaura NetworkManager para que SSH
# vuelva solo.
#
# Uso directo (normalmente no hace falta):
#   sudo DD_ALLOW_DISCONNECT=1 /usr/local/sbin/dd-monitor 30 6
#
# Args:
#   $1 duración en segundos (default 30)
#   $2 canal (default: canal actual de wlan0, o 6)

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

# Guard de TTY: si no venimos de systemd (INVOCATION_ID) ni se autorizó
# explícitamente el corte, exigir dd-monitor-launch para no matar SSH.
if [[ -z "${INVOCATION_ID:-}" && "${DD_ALLOW_DISCONNECT:-0}" != "1" ]]; then
  TTYNAME="$(tty 2>/dev/null || true)"
  # En una TTY local (/dev/tty1, ...) no se corta ninguna sesión remota. En
  # SSH o terminal gráfica (/dev/pts/*) sí hay que usar dd-monitor-launch.
  if [[ "${TTYNAME}" != /dev/tty* || "${TTYNAME}" == /dev/pts/* ]]; then
    cat >&2 <<'EOF'
Esto va a cortar SSH mientras captura.
Lanzalo con:
  sudo /usr/local/sbin/dd-monitor-launch [segundos] [canal]

O, si sabés lo que hacés:
  sudo DD_ALLOW_DISCONNECT=1 /usr/local/sbin/dd-monitor [segundos] [canal]
EOF
    exit 1
  fi
fi

DURATION="${1:-30}"
CHANNEL="${2:-}"
[[ "${DURATION}" =~ ^[1-9][0-9]*$ ]] || die "duración inválida: ${DURATION}"
[[ -z "${CHANNEL}" || "${CHANNEL}" =~ ^[0-9]+$ ]] || die "canal inválido: ${CHANNEL}"

OUT="${DD_CAPTURE_DIR}"
STAMP="$(date +%Y%m%d-%H%M%S)"
LOG="${OUT}/monitor-${STAMP}.log"
PCAP="${OUT}/monitor-${STAMP}.pcap"
MON_IF=""
CLEANED=0

mkdir -p "${OUT}"
chown "${DD_USER}" "${OUT}" 2>/dev/null || true
exec > >(tee -a "${LOG}") 2>&1

cleanup() {
  [[ ${CLEANED} -eq 1 ]] && return 0
  CLEANED=1
  echo
  echo "== Restaurando modo normal =="
  if [[ -n "${MON_IF}" ]]; then
    ip link set "${MON_IF}" down 2>/dev/null || true
    iw dev "${MON_IF}" del 2>/dev/null || true
    airmon-ng stop "${MON_IF}" >/dev/null 2>&1 || true
  fi
  ip link set wlan0 up 2>/dev/null || true
  systemctl start NetworkManager >/dev/null 2>&1 || true
  systemctl start wpa_supplicant >/dev/null 2>&1 || true
  sleep 2
  nmcli device connect wlan0 >/dev/null 2>&1 || true
  for _ in {1..20}; do
    nmcli -t -f GENERAL.STATE device show wlan0 2>/dev/null | grep -q connected && break
    sleep 1
  done
  # airmon-ng check kill también detiene avahi-daemon; sin él no se resuelve
  # faci-pi-zero.local desde el portátil después de una captura.
  systemctl restart avahi-daemon >/dev/null 2>&1 \
    || systemctl start avahi-daemon >/dev/null 2>&1 || true
  chown -R "${DD_USER}" "${OUT}" 2>/dev/null || true
  echo "Log:  ${LOG}"
  echo "PCAP: ${PCAP}"
  if ! nmcli -t -f GENERAL.STATE device show wlan0 2>/dev/null | grep -q connected; then
    echo "AVISO: wlan0 no reconectó. Si SSH no vuelve, reiniciá la Pi desde la pantalla local."
  fi
}
trap cleanup EXIT
trap 'exit 130' INT TERM

echo "== Monitor mode =="
echo "Fecha:    $(date -Is)"
echo "Duración: ${DURATION}s"
echo "Salida:   ${OUT}"

# Antes de cortar NetworkManager, guardar el canal actual del AP.
if [[ -z "${CHANNEL}" ]]; then
  CHANNEL="$(iw dev wlan0 info 2>/dev/null | awk '/channel/ {print $2; exit}')"
fi
echo "Canal:    ${CHANNEL:-auto}"

# Cortar NetworkManager/wpa_supplicant para que no peleen por la interfaz.
airmon-ng check kill >/dev/null 2>&1 || true

# Crear la interfaz monitor. airmon-ng es el camino probado en Kali/Pi OS.
airmon-ng start wlan0 >/dev/null 2>&1 || true

# Detectar la interfaz monitor creada.
while read -r line; do
  iface="$(awk '{print $2}' <<<"${line}")"
  if [[ -n "${iface}" ]] && iw dev "${iface}" info 2>/dev/null | grep -q "type monitor"; then
    MON_IF="${iface}"
    break
  fi
done < <(iw dev 2>/dev/null | grep -E '^[[:space:]]*Interface ')

# Fallback si airmon-ng no la creó.
if [[ -z "${MON_IF}" ]]; then
  PHY="$(iw dev wlan0 info 2>/dev/null | awk '/wiphy/ {print "phy"$2; exit}')"
  if [[ -n "${PHY}" ]]; then
    iw phy "${PHY}" interface add wlan0mon type monitor >/dev/null 2>&1 || true
    MON_IF="wlan0mon"
  fi
fi

if [[ -z "${MON_IF}" ]] || ! iw dev "${MON_IF}" info 2>/dev/null | grep -q "type monitor"; then
  echo "ERROR: no se pudo crear una interfaz monitor." >&2
  echo "Revisá: dmesg | grep -i brcmfmac; iw phy | grep -A8 'Supported interface modes'" >&2
  exit 1
fi

echo "Interfaz: ${MON_IF}"
ip link set "${MON_IF}" up

if [[ -z "${CHANNEL}" ]]; then
  CHANNEL="$(iw dev "${MON_IF}" info 2>/dev/null | awk '/channel/ {print $2; exit}')"
  CHANNEL="${CHANNEL:-6}"
fi

iw dev "${MON_IF}" set channel "${CHANNEL}" >/dev/null 2>&1 \
  && echo "Canal fijado: ${CHANNEL}" \
  || echo "AVISO: no se pudo fijar canal ${CHANNEL}; se usa el actual."

echo "Capturando ${DURATION}s con tcpdump..."
timeout "${DURATION}" tcpdump -i "${MON_IF}" -w "${PCAP}" -U -n \
  >/dev/null 2>"${OUT}/tcpdump-${STAMP}.err" || true

echo
echo "== Muestra de la captura =="
tcpdump -r "${PCAP}" -nn 2>/dev/null | head -20 || true

if [[ -s "${PCAP}" ]]; then
  echo
  echo "PCAP OK: $(stat -c '%s bytes' "${PCAP}")"
else
  echo
  echo "AVISO: el PCAP está vacío. Probá otro canal o mirá el log de tcpdump."
fi
