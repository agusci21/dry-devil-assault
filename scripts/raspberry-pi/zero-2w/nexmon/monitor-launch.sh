#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
#
# monitor-launch.sh — lanza dd-monitor como unidad systemd independiente.
#
# Se instala como /usr/local/sbin/dd-monitor-launch. Al ejecutarse desde SSH,
# la captura sigue aunque la sesión se corte; al terminar, dd-monitor restaura
# NetworkManager y SSH vuelve solo.
#
# Uso:
#   sudo /usr/local/sbin/dd-monitor-launch [segundos] [canal]
#
# Ejemplo:
#   sudo /usr/local/sbin/dd-monitor-launch 30 6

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

DURATION="${1:-30}"
CHANNEL="${2:-}"

[[ "${DURATION}" =~ ^[1-9][0-9]*$ ]] || die "duración inválida: ${DURATION}"
[[ -z "${CHANNEL}" || "${CHANNEL}" =~ ^[0-9]+$ ]] || die "canal inválido: ${CHANNEL}"

if systemctl list-units --type=service --state=active --no-legend 'dd-monitor-*' 2>/dev/null | grep -q .; then
  warn "ya hay una captura dd-monitor activa:"
  systemctl list-units --type=service --state=active --no-legend 'dd-monitor-*' >&2 || true
  exit 1
fi

UNIT="dd-monitor-$(date +%Y%m%d-%H%M%S)"

systemd-run \
  --unit="${UNIT}" \
  --collect \
  --property=Type=simple \
  --property=TimeoutStartSec=10min \
  --setenv=DD_ALLOW_DISCONNECT=1 \
  /usr/local/sbin/dd-monitor "${DURATION}" "${CHANNEL}"

cat <<EOF

Captura lanzada: ${UNIT}
  Duración: ${DURATION}s
  Canal:    ${CHANNEL:-auto (canal actual del AP)}
  Salida:   ${DD_CAPTURE_DIR}

SSH se va a cortar ahora. Volvé a conectarte por SSH en ~$((DURATION + 15))s.

Seguimiento y resultados:
  journalctl -u ${UNIT} -b --no-pager
  ls -lh ${DD_CAPTURE_DIR}/
EOF
