#!/usr/bin/env bash
#
# Reconstruye y reinstala Dry Devil en la Raspberry Pi en un solo paso:
#   1. compila el .deb arm64 con Docker Buildx;
#   2. detiene y desinstala la versión anterior en la Pi;
#   3. copia e instala el .deb nuevo;
#   4. reinicia el servicio y muestra los últimos logs.
#
# Uso:
#   ./scripts/redeploy_raspi.sh
#   RASPI_HOST=faci@192.168.1.50 ./scripts/redeploy_raspi.sh
#   SKIP_BUILD=1 ./scripts/redeploy_raspi.sh
#   FORCE=1 ./scripts/redeploy_raspi.sh
#
# Variables:
#   RASPI_HOST  usuario@host (por defecto faci@faci-pi-zero.local)
#   VERSION     versión del paquete. OPCIONAL: si no se define (o está vacía),
#               buildx.sh autogenera `<base pubspec>+<UTC stamp>.g<hash12>`,
#               p. ej. 0.1.2+20261028T111148Z.gad6bf0b9af9d. Si la definís a
#               mano se propaga tal cual (entonces no hay hash que comparar y
#               siempre se reinstala).
#   PLATFORMS   plataforma Buildx (por defecto linux/arm64)
#   SKIP_BUILD  si vale 1, reutiliza el .deb más reciente de dist/
#   FORCE       si vale 1, recompila y reinstala aunque no haya cambios; con
#               SKIP_BUILD=1 solo reinstala (por defecto 0)
#
# Skip por hash:
#   El hash de `.g<hash12>` cubre `lib/` + `pubspec.yaml` + `pubspec.lock`. Si
#   el hash del árbol local coincide con el de la versión instalada en la Pi,
#   no hay cambios: el script termina con `status=skipped` ANTES de compilar,
#   purgar o reiniciar. `FORCE=1` desactiva ese skip.
#
# El script pide la contraseña de sudo en la Pi para desinstalar/instalar.
#
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd -- "${SCRIPT_DIR}/.." && pwd)"
# shellcheck source=lib/version.sh
source "${SCRIPT_DIR}/lib/version.sh"

RASPI_HOST="${RASPI_HOST:-faci@faci-pi-zero.local}"
# VERSION es opcional: vacía => buildx.sh autogenera el stamp+hash.
VERSION="${VERSION:-}"
PLATFORMS="${PLATFORMS:-linux/arm64}"
SKIP_BUILD="${SKIP_BUILD:-0}"
FORCE="${FORCE:-0}"

SSH_OPTS=(-o ConnectTimeout=10)
if [[ -t 0 ]]; then
  SSH_OPTS+=(-t)
fi

echo "→ Destino: ${RASPI_HOST}"

if ! LOCAL_HASH="$(dd_source_hash)"; then
  echo "No se pudo calcular el hash del árbol local en ${REPO_ROOT}." >&2
  exit 1
fi

# Versión instalada en la Pi (sin -t: la salida no debe llevar CRLF). El
# `|| true` remoto tolera que el paquete no esté instalado; si falla el SSH en
# sí, se aborta antes de compilar (un build arm64 bajo QEMU es muy lento como
# para descubrir la falta de conexión al final).
REMOTE_VERSION=""
if ! REMOTE_VERSION_OUT="$(ssh -o ConnectTimeout=10 "$RASPI_HOST" \
  "dpkg-query -W -f='\${Version}' dry-devil 2>/dev/null || true")"; then
  echo "No se pudo conectar por SSH a ${RASPI_HOST}." >&2
  echo "¿Está encendida y resuelve el nombre? Prueba:" >&2
  echo "  RASPI_HOST=${RASPI_HOST} $0" >&2
  exit 1
fi
REMOTE_VERSION="${REMOTE_VERSION_OUT%%$'\n'*}"
REMOTE_VERSION="${REMOTE_VERSION//$'\r'/}"
REMOTE_VERSION="${REMOTE_VERSION//$'\0'/}"
REMOTE_VERSION="${REMOTE_VERSION#"${REMOTE_VERSION%%[![:space:]]*}"}"
REMOTE_VERSION="${REMOTE_VERSION%"${REMOTE_VERSION##*[![:space:]]}"}"

REMOTE_HASH="$(dd_hash_from_version "$REMOTE_VERSION")"

# Skip por hash igual: nada que compilar, purgar ni reiniciar. Sin hash local
# no hay comparación posible, así que nunca se salta.
if [[ "$FORCE" != "1" && -n "$LOCAL_HASH" && "$REMOTE_HASH" == "$LOCAL_HASH" ]]; then
  echo "✓ Sin cambios: ${RASPI_HOST} ya tiene el build ${LOCAL_HASH}."
  echo "  Versión instalada: ${REMOTE_VERSION:-<desconocida>}"
  echo "  Para recompilar y reinstalar de todos modos: FORCE=1 $0"
  echo "status=skipped"
  exit 0
fi

if [[ "$SKIP_BUILD" != "1" ]]; then
  echo "→ Compilando .deb ${VERSION:-<autogenerada>} para ${PLATFORMS} ..."
  (cd "$REPO_ROOT" && PLATFORMS="$PLATFORMS" VERSION="$VERSION" ./scripts/buildx.sh)
else
  echo "→ SKIP_BUILD=1: se reutiliza el .deb más reciente de dist/"
fi

echo "→ Deteniendo y desinstalando la versión anterior en ${RASPI_HOST} ..."
ssh "${SSH_OPTS[@]}" "$RASPI_HOST" '
  set -e
  sudo systemctl stop dry_devil 2>/dev/null || true
  sudo pkill -f "/opt/dry_devil/dry_devil" 2>/dev/null || true
  sudo apt-get purge -y dry-devil 2>/dev/null || sudo apt-get remove -y dry-devil 2>/dev/null || true
  sudo rm -rf /opt/dry_devil
'
echo "→ Copiando e instalando el .deb nuevo ..."
# FORCE se propaga para que el copiado no vuelva a saltarse por hash (p. ej.
# tras un purge, o con VERSION fijada a mano).
(cd "$REPO_ROOT" && FORCE="$FORCE" ./scripts/copy_and_install_in_raspi.sh "$RASPI_HOST")

echo "→ Reiniciando el servicio ..."
ssh "${SSH_OPTS[@]}" "$RASPI_HOST" '
  sudo systemctl restart dry_devil 2>/dev/null || sudo systemctl start dry_devil 2>/dev/null || true
'

sleep 2
echo "→ Últimos logs de la Pi:"
ssh "${SSH_OPTS[@]}" "$RASPI_HOST" 'tail -n 80 /var/log/dry_devil/dry_devil.log 2>/dev/null || true'

echo "✓ Reinstalación terminada."
echo "  Si la app no arrancó automáticamente, iniciá el kiosco con:"
echo "  ssh ${RASPI_HOST} 'sudo systemctl start dry_devil'"
echo "status=installed"
