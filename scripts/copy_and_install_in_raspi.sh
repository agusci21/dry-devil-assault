#!/usr/bin/env bash
#
# Copia el .deb arm64 a la Raspberry Pi y lo instala.
#
# Uso:
#   ./scripts/copy_and_install_in_raspi.sh [usuario@host]
#
# Variables de entorno:
#   RASPI_HOST  usuario@host destino   (por defecto faci@faci-pi-zero.local)
#   DEB_DIR  directorio de los .deb (por defecto dist)
#
# Ejemplos:
#   ./scripts/copy_and_install_in_raspi.sh
#   RASPI_HOST=faci@faci-pi-zero ./scripts/copy_and_install_in_raspi.sh
#
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd -- "${SCRIPT_DIR}/.." && pwd)"

RASPI_HOST="${1:-${RASPI_HOST:-faci@faci-pi-zero.local}}"
DEB_DIR="${DEB_DIR:-${REPO_ROOT}/dist}"

if [[ ! -d "$DEB_DIR" ]]; then
  echo "No existe el directorio ${DEB_DIR}." >&2
  echo "Genera el paquete con: PLATFORMS=linux/arm64 ./scripts/buildx.sh" >&2
  exit 1
fi

# Coge el .deb arm64 más reciente, incluso si Buildx lo dejó en dist/ o en
# dist/linux_arm64/. Antes se miraba solo dist/linux_arm64 y podía instalar un
# paquete viejo.
DEB="$(find "$DEB_DIR" -type f -name 'dry_devil_*_arm64.deb' -printf '%T@ %p\n' \
  | sort -nr | head -n 1 | cut -d' ' -f2- || true)"

if [[ -z "$DEB" || ! -f "$DEB" ]]; then
  echo "No se encontró ningún dry_devil_*_arm64.deb en ${DEB_DIR}." >&2
  echo "Genera el paquete con: PLATFORMS=linux/arm64 ./scripts/buildx.sh" >&2
  exit 1
fi

REMOTE_DEB="/tmp/$(basename -- "$DEB")"

# Reutiliza una sola conexión SSH (ControlMaster) para no pedir la contraseña
# tres veces: comprobación + scp + instalación.
CONTROL_PATH="${TMPDIR:-/tmp}/dry-devil-ssh-%C"
SSH_COMMON=(
  -o ConnectTimeout=10
  -o ControlMaster=auto
  -o ControlPath="${CONTROL_PATH}"
  -o ControlPersist=60
)
# -t solo si hay terminal, para que sudo pueda pedir contraseña sin romper
# ejecuciones no interactivas (CI, scripts). scp no acepta -t.
SSH_OPTS=("${SSH_COMMON[@]}")
if [[ -t 0 ]]; then
  SSH_OPTS+=(-t)
fi
SCP_OPTS=("${SSH_COMMON[@]}")

cleanup() {
  ssh -o ControlPath="${CONTROL_PATH}" -O exit "$RASPI_HOST" >/dev/null 2>&1 || true
}
trap cleanup EXIT

echo "→ Comprobando arquitectura de ${RASPI_HOST} ..."
# -T (sin pseudo-terminal): con -t la salida remota acaba en CRLF y la
# comparación con "arm64" fallaría.
if ! SSH_OUT="$(ssh -T "${SSH_COMMON[@]}" "$RASPI_HOST" 'dpkg --print-architecture')"; then
  echo "No se pudo conectar por SSH a ${RASPI_HOST}." >&2
  echo "¿Está encendida y resuelve el nombre? Prueba:" >&2
  echo "  RASPI_HOST=faci@faci-pi-zero.local $0" >&2
  echo "Si usas clave SSH: ssh-copy-id ${RASPI_HOST}" >&2
  exit 1
fi

# Normaliza la respuesta: primera línea, sin CR/NUL ni espacios sobrantes.
REMOTE_ARCH="${SSH_OUT%%$'\n'*}"
REMOTE_ARCH="${REMOTE_ARCH//$'\r'/}"
REMOTE_ARCH="${REMOTE_ARCH//$'\0'/}"
REMOTE_ARCH="${REMOTE_ARCH#"${REMOTE_ARCH%%[![:space:]]*}"}"
REMOTE_ARCH="${REMOTE_ARCH%"${REMOTE_ARCH##*[![:space:]]}"}"

if [[ -z "$REMOTE_ARCH" ]]; then
  echo "No pude determinar la arquitectura de ${RASPI_HOST}." >&2
  exit 1
fi
if [[ "$REMOTE_ARCH" != "arm64" ]]; then
  echo "La Pi responde como '${REMOTE_ARCH}', pero el .deb es arm64." >&2
  echo "Hace falta Raspberry Pi OS de 64 bits (arm64)." >&2
  exit 1
fi

echo "→ Copiando $(basename -- "$DEB") a ${RASPI_HOST}:${REMOTE_DEB} ..."
scp "${SCP_OPTS[@]}" -- "$DEB" "${RASPI_HOST}:${REMOTE_DEB}"

echo "→ Instalando en ${RASPI_HOST} (puede pedirte la contraseña de sudo) ..."
# apt (en vez de dpkg -i) resuelve las dependencias y evita el estado roto.
# Se borra el .deb remoto pase lo que pase, conservando el código de salida.
ssh "${SSH_OPTS[@]}" "$RASPI_HOST" \
  "sudo apt-get install -y '${REMOTE_DEB}'; rc=\$?; rm -f '${REMOTE_DEB}'; exit \$rc"

echo "✓ Instalado en /opt/dry_devil/dry_devil"
echo "  Arrancar: sudo systemctl start dry_devil"
