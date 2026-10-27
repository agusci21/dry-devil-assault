#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
#
# lib.sh — helpers compartidos del toolkit Nexmon para la Pi Zero 2 W.
#
# Este archivo se sourcea, no se ejecuta. No activa set -e/-u ni cambia el modo
# del shell que lo carga. Define la configuración de usuario y los helpers de
# salida que usan el resto de scripts.

if [[ -z "${SCRIPT_DIR:-}" ]]; then
  SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
fi
export SCRIPT_DIR

# Raíz del repo cuando lib.sh se usa desde scripts/raspberry-pi/zero-2w/nexmon.
# No es necesaria para los scripts instalados en /usr/local/sbin.
REPO_ROOT="$(cd -- "${SCRIPT_DIR}/../../../.." 2>/dev/null && pwd || true)"
export REPO_ROOT

export PATH="/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin:${PATH:-}"

DD_CONFIG="${DD_CONFIG:-/etc/dd-nexmon.conf}"
DD_USER="${DD_USER:-}"
DD_HOME="${DD_HOME:-}"
DD_CAPTURE_DIR="${DD_CAPTURE_DIR:-}"

# La configuración instalada solo contiene DD_USER, DD_HOME y DD_CAPTURE_DIR.
if [[ -r "${DD_CONFIG}" ]]; then
  # shellcheck disable=SC1090
  source "${DD_CONFIG}"
fi

say() { printf '\n== %s ==\n' "$*"; }
info() { printf '→ %s\n' "$*"; }
warn() { printf '⚠ %s\n' "$*" >&2; }
die() { printf '✗ %s\n' "$*" >&2; exit 1; }

require_root() {
  if [[ "${EUID}" -ne 0 ]]; then
    die "ejecutá este script con sudo/root"
  fi
}

# Prioridad: DD_USER explícito (argumento o config) > SUDO_USER > primer usuario
# normal (UID >= 1000). El home sale de getent; si no existe, /home/<usuario>.
detect_user() {
  local candidate home

  if [[ -n "${DD_USER:-}" ]]; then
    candidate="${DD_USER}"
  elif [[ -n "${SUDO_USER:-}" ]]; then
    candidate="${SUDO_USER}"
  else
    # Sin `exit` en awk: con pipefail, cerrar el pipe antes de que getent
    # termine puede devolver SIGPIPE y abortar por set -e.
    candidate="$(getent passwd 2>/dev/null \
      | awk -F: '$3 >= 1000 && $3 != 65534 && first == "" { first = $1 } END { print first }' \
      || true)"
  fi

  # Fallback final para una imagen sin usuarios normales.
  if [[ -z "${candidate}" ]]; then
    candidate="faci"
  fi

  DD_USER="${candidate}"
  home="$(getent passwd "${DD_USER}" 2>/dev/null | awk -F: 'NR == 1 { print $6 }' || true)"
  if [[ -z "${home}" ]]; then
    home="/home/${DD_USER}"
  fi

  DD_HOME="${home}"
  DD_CAPTURE_DIR="${DD_CAPTURE_DIR:-${DD_HOME}/captures}"
  export DD_USER DD_HOME DD_CAPTURE_DIR
}

# Escribe /etc/dd-nexmon.conf con modo 0644. Requiere root (lo valida el caller).
write_config() {
  local tmp

  if [[ -z "${DD_USER:-}" || -z "${DD_HOME:-}" || -z "${DD_CAPTURE_DIR:-}" ]]; then
    die "faltan DD_USER/DD_HOME/DD_CAPTURE_DIR; llamá a detect_user primero"
  fi

  tmp="$(mktemp "${DD_CONFIG}.XXXXXX")"
  {
    printf 'DD_USER=%q\n' "${DD_USER}"
    printf 'DD_HOME=%q\n' "${DD_HOME}"
    printf 'DD_CAPTURE_DIR=%q\n' "${DD_CAPTURE_DIR}"
  } >"${tmp}"
  chmod 0644 "${tmp}"
  mv -f "${tmp}" "${DD_CONFIG}"
  info "Configuración escrita en ${DD_CONFIG} (modo 0644)"
}

detect_user
