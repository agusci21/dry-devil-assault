#!/usr/bin/env bash
#
# Copia el .deb de la arquitectura remota (amd64 o arm64) a la Raspberry Pi /
# equipo Linux y lo instala.
#
# Uso:
#   ./scripts/copy_and_install_in_raspi.sh [usuario@host]
#
# Variables de entorno:
#   RASPI_HOST  usuario@host destino   (por defecto faci@faci-pi-zero.local);
#               acepta un alias de ~/.ssh/config
#   DEB_DIR  directorio de los .deb (por defecto dist)
#   FORCE    si vale 1, reinstala aunque el hash coincida (por defecto 0)
#
# Arquitectura:
#   Se consulta `dpkg --print-architecture` en el host remoto y se instala el
#   .deb correspondiente (amd64, arm64). Si el host responde con otra
#   arquitectura, o no hay .deb para ella en DEB_DIR, el script aborta sin
#   instalar y sugiere cómo compilarlo.
#
# Versionado y criterio de hash:
#   ./scripts/build-deb-package.sh autogenera la versión
#   `<base>+<UTC stamp>.g<hash12>`,
#   p. ej. 0.1.2+20261028T111148Z.gad6bf0b9af9d, y el paquete se llama
#   dry_devil_<version>_<arch>.deb. <hash12> es el hash determinista de
#   `lib/` + `pubspec.yaml` + `pubspec.lock` y se repite literalmente en la
#   versión instalada, así que un .deb es "el mismo build" si su hash coincide
#   con el de la versión instalada en el host remoto.
#   Los .deb antiguos sin `.g<hash>` no tienen hash que comparar: se instalan
#   siempre (nunca producen un skip falso). `FORCE=1` fuerza reinstalar aunque
#   el hash coincida.
#
# Ejemplos:
#   ./scripts/copy_and_install_in_raspi.sh
#   RASPI_HOST=faci@faci-pi-zero ./scripts/copy_and_install_in_raspi.sh
#   FORCE=1 ./scripts/copy_and_install_in_raspi.sh
#
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd -- "${SCRIPT_DIR}/.." && pwd)"
# shellcheck source=lib/version.sh
source "${SCRIPT_DIR}/lib/version.sh"

RASPI_HOST="${1:-${RASPI_HOST:-faci@faci-pi-zero.local}}"
DEB_DIR="${DEB_DIR:-${REPO_ROOT}/dist}"
FORCE="${FORCE:-0}"

if [[ ! -d "$DEB_DIR" ]]; then
  echo "No existe el directorio ${DEB_DIR}." >&2
  echo "Genera el paquete con: ./scripts/build-deb-package.sh" >&2
  exit 1
fi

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
# comparación con la arquitectura esperada fallaría.
if ! SSH_OUT="$(ssh -T "${SSH_COMMON[@]}" "$RASPI_HOST" 'dpkg --print-architecture')"; then
  echo "No se pudo conectar por SSH a ${RASPI_HOST}." >&2
  echo "¿Está encendida y resuelve el nombre? Prueba:" >&2
  echo "  RASPI_HOST=${RASPI_HOST} $0" >&2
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

# Solo se publican .deb para amd64 y arm64. Cualquier otra arquitectura remota
# (armhf, i386, …) no tiene paquete y no debe intentarse instalar.
case "$REMOTE_ARCH" in
  amd64 | arm64) ;;
  *)
    echo "✗ arquitectura remota no soportada: ${REMOTE_ARCH}" >&2
    echo "Dry Devil se empaqueta para amd64 y arm64." >&2
    echo "Compila el paquete con: ./scripts/build-deb-package.sh" >&2
    exit 1
    ;;
esac

# Coge el .deb de la arquitectura remota más reciente, incluso si Buildx lo
# dejó en dist/ o en dist/linux_<arch>/. Antes se miraba solo un subdirectorio y
# podía instalar un paquete viejo. `|| true`: sin .deb, dd_latest_deb devuelve 1
# y el mensaje de abajo explica qué hacer.
DEB="$(dd_latest_deb "$DEB_DIR" "$REMOTE_ARCH" || true)"

if [[ -z "$DEB" || ! -f "$DEB" ]]; then
  echo "No se encontró ningún dry_devil_*_${REMOTE_ARCH}.deb en ${DEB_DIR}." >&2
  echo "Genera el paquete con: PLATFORMS=linux/${REMOTE_ARCH} ./scripts/build-deb-package.sh" >&2
  exit 1
fi

# Versión del paquete elegido: metadata real del .deb si hay dpkg-deb; si no
# está o falla, se deduce del nombre dry_devil_<version>_<arch>.deb.
DEB_NAME="$(basename -- "$DEB")"
DEB_VERSION=""
if command -v dpkg-deb >/dev/null 2>&1; then
  DEB_VERSION="$(dpkg-deb -f "$DEB" Version 2>/dev/null || true)"
  DEB_VERSION="${DEB_VERSION%%$'\n'*}"
  DEB_VERSION="${DEB_VERSION//$'\r'/}"
  DEB_VERSION="${DEB_VERSION//$'\0'/}"
  DEB_VERSION="${DEB_VERSION#"${DEB_VERSION%%[![:space:]]*}"}"
  DEB_VERSION="${DEB_VERSION%"${DEB_VERSION##*[![:space:]]}"}"
fi
if [[ -z "$DEB_VERSION" && "$DEB_NAME" =~ ^dry_devil_(.+)_[^_]+\.deb$ ]]; then
  DEB_VERSION="${BASH_REMATCH[1]}"
fi

# Hash del build local. Vacío si la versión no lleva `.g<hash>` (paquete viejo
# o VERSION fijada a mano): en ese caso no hay skip posible.
LOCAL_HASH="$(dd_hash_from_version "$DEB_VERSION")"

REMOTE_DEB="/tmp/${DEB_NAME}"

# Versión instalada (misma sesión ControlMaster). El `|| true` remoto evita
# fallar si el paquete no está instalado; el `if` local evita que set -e
# aborte si la consulta en sí no se pudo ejecutar.
REMOTE_VERSION=""
if SSH_VERSION_OUT="$(ssh -T "${SSH_COMMON[@]}" "$RASPI_HOST" \
  "dpkg-query -W -f='\${Version}' dry-devil 2>/dev/null || true")"; then
  REMOTE_VERSION="${SSH_VERSION_OUT%%$'\n'*}"
  REMOTE_VERSION="${REMOTE_VERSION//$'\r'/}"
  REMOTE_VERSION="${REMOTE_VERSION//$'\0'/}"
  REMOTE_VERSION="${REMOTE_VERSION#"${REMOTE_VERSION%%[![:space:]]*}"}"
  REMOTE_VERSION="${REMOTE_VERSION%"${REMOTE_VERSION##*[![:space:]]}"}"
fi

REMOTE_HASH="$(dd_hash_from_version "$REMOTE_VERSION")"

# Skip por hash igual: mismo build ya instalado. Nunca se salta si no hay hash
# local (paquete viejo sin `.g<hash>`) ni con FORCE=1.
if [[ "$FORCE" != "1" && -n "$LOCAL_HASH" && "$REMOTE_HASH" == "$LOCAL_HASH" ]]; then
  echo "✓ Sin cambios: ${RASPI_HOST} ya tiene el build ${LOCAL_HASH}."
  echo "  Versión instalada: ${REMOTE_VERSION:-<desconocida>}"
  echo "  Paquete local:     ${DEB_NAME} (${DEB_VERSION:-<sin versión>})"
  echo "  Para reinstalar de todos modos: FORCE=1 $0 ${RASPI_HOST}"
  echo "status=skipped"
  exit 0
fi

echo "→ Copiando ${DEB_NAME} a ${RASPI_HOST}:${REMOTE_DEB} ..."
scp "${SCP_OPTS[@]}" -- "$DEB" "${RASPI_HOST}:${REMOTE_DEB}"

echo "→ Instalando en ${RASPI_HOST} (puede pedirte la contraseña de sudo) ..."
# apt (en vez de dpkg -i) resuelve las dependencias y evita el estado roto.
# Con FORCE=1 hace falta --reinstall: si la versión instalada es idéntica,
# apt-get install normal no reinstala y el FORCE quedaría en un no-op.
# Se borra el .deb remoto pase lo que pase, conservando el código de salida.
APT_INSTALL="apt-get install -y"
if [[ "$FORCE" == "1" ]]; then
  APT_INSTALL="apt-get install --reinstall -y"
fi
ssh "${SSH_OPTS[@]}" "$RASPI_HOST" \
  "sudo ${APT_INSTALL} '${REMOTE_DEB}'; rc=\$?; rm -f '${REMOTE_DEB}'; exit \$rc"

echo "✓ Instalado en /opt/dry_devil/dry_devil"
echo "→ Reactivando API de control y terminal Bluetooth ..."
ssh "${SSH_OPTS[@]}" "$RASPI_HOST" '
  sudo systemctl restart dry-devil-control 2>/dev/null || sudo systemctl start dry-devil-control 2>/dev/null || true
  sudo systemctl restart dry-devil-btshell 2>/dev/null || sudo systemctl start dry-devil-btshell 2>/dev/null || true
'
echo "  Arrancar app de escritorio: sudo systemctl start dry_devil"
echo "status=installed"
