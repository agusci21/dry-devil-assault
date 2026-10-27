#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
#
# fetch-deps.sh — descarga y verifica los .deb externos del toolkit Nexmon.
#
# Los binarios no se versionan en el repo: el driver es GPL y el firmware es
# non-free. Este script los baja desde las URLs fijadas, comprueba su SHA256 y
# los deja en vendor/ (o en --dest DIR). No requiere root.
#
# Uso:
#   ./fetch-deps.sh
#   ./fetch-deps.sh --dest /tmp/nexmon-debs
#   ./fetch-deps.sh --force

set -Eeuo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib.sh
source "${SCRIPT_DIR}/lib.sh"

DRIVER_FILE="brcmfmac-nexmon-dkms_6.18.39.3_all.deb"
DRIVER_URL="https://github.com/jayofelony/brcmfmac-nexmon-dkms/releases/download/v6.18.39.3/${DRIVER_FILE}"
DRIVER_SHA="3907d99f3b274db80db66c1b1377fac3590fa87c1aeb62620c9079da1e1e9b33"

FIRMWARE_FILE="firmware-nexmon_0.2_all.deb"
FIRMWARE_URL="https://http.kali.org/kali/pool/non-free-firmware/f/firmware-nexmon/${FIRMWARE_FILE}"
FIRMWARE_SHA="2e0b25cd01df3df877cbf614aaa111c431fc5f0d49ee708e4b99d727dadf008e"

DEST="${SCRIPT_DIR}/vendor"
FORCE=0

usage() {
  cat <<'EOF'
Uso: fetch-deps.sh [--dest DIR] [--force]

  --dest DIR   Directorio destino (por defecto vendor/ junto a este script).
  --force      Vuelve a descargar aunque el archivo ya exista y sea válido.
  -h, --help   Muestra esta ayuda.

Descarga el driver brcmfmac-nexmon 6.18.39.3 y el firmware-nexmon 0.2 de Kali,
verifica sus SHA256 y no sobrescribe archivos válidos.
EOF
}

while [[ $# -gt 0 ]]; do
  case "${1}" in
    --dest)
      [[ $# -ge 2 && -n "${2}" ]] || die "--dest requiere un directorio"
      DEST="${2}"
      shift 2
      ;;
    --dest=*)
      DEST="${1#--dest=}"
      [[ -n "${DEST}" ]] || die "--dest requiere un directorio"
      shift
      ;;
    --force)
      FORCE=1
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      usage >&2
      die "opción desconocida: ${1}"
      ;;
  esac
done

file_sha256() {
  sha256sum "$1" | awk '{print $1}'
}

verify_file() {
  local file="$1"
  local expected="$2"
  local actual

  [[ -f "${file}" ]] || return 1
  actual="$(file_sha256 "${file}")"
  [[ "${actual}" == "${expected}" ]]
}

download() {
  local url="$1"
  local out="$2"

  if command -v curl >/dev/null 2>&1; then
    curl -fL --retry 3 --retry-delay 2 --connect-timeout 20 -o "${out}" "${url}"
  elif command -v wget >/dev/null 2>&1; then
    wget --tries=3 --timeout=30 -O "${out}" "${url}"
  else
    die "se necesita curl o wget para descargar las dependencias"
  fi
}

missing_hint() {
  local name="$1"
  local target="$2"
  local url="$3"
  local sha="$4"

  warn "No se pudo obtener ${name}."
  cat >&2 <<EOF

Colocá el archivo manualmente en:
  ${target}

Fuente:
  ${url}

SHA256 esperado:
  ${sha}

Después verificá con:
  sha256sum ${target}

EOF
  die "falta ${target}"
}

fetch_one() {
  local name="$1"
  local url="$2"
  local sha="$3"
  local file="$4"
  local target="${DEST}/${file}"
  local tmp="${target}.part"
  local actual

  if [[ -f "${target}" && "${FORCE}" -eq 0 ]]; then
    if verify_file "${target}" "${sha}"; then
      info "${name}: ya existe y el SHA256 coincide (${target})"
      return 0
    fi
    warn "${name}: SHA256 incorrecto en ${target}; se vuelve a descargar"
  fi

  rm -f "${tmp}"
  info "${name}: descargando ${url}"
  if ! download "${url}" "${tmp}"; then
    rm -f "${tmp}"
    missing_hint "${name}" "${target}" "${url}" "${sha}"
  fi

  if verify_file "${tmp}" "${sha}"; then
    mv -f "${tmp}" "${target}"
    info "${name}: OK -> ${target}"
    return 0
  fi

  actual="$(file_sha256 "${tmp}" 2>/dev/null || true)"
  rm -f "${tmp}"
  warn "${name}: el SHA256 no coincide"
  warn "  esperado: ${sha}"
  warn "  obtenido: ${actual:-<sin archivo>}"
  missing_hint "${name}" "${target}" "${url}" "${sha}"
}

mkdir -p "${DEST}" || die "no se pudo crear ${DEST}"
[[ -w "${DEST}" ]] || die "no hay permiso de escritura en ${DEST}"
DEST="$(cd -- "${DEST}" && pwd)"

fetch_one "driver" "${DRIVER_URL}" "${DRIVER_SHA}" "${DRIVER_FILE}"
fetch_one "firmware" "${FIRMWARE_URL}" "${FIRMWARE_SHA}" "${FIRMWARE_FILE}"

say "Dependencias listas en ${DEST}"
printf '  %s\n    %s\n' "${DRIVER_FILE}" "${DRIVER_SHA}"
printf '  %s\n    %s\n' "${FIRMWARE_FILE}" "${FIRMWARE_SHA}"
