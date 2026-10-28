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
#
# Variables:
#   RASPI_HOST  usuario@host (por defecto faci@faci-pi-zero.local)
#   VERSION     versión del paquete (por defecto 0.1.2)
#   PLATFORMS   plataforma Buildx (por defecto linux/arm64)
#   SKIP_BUILD  si vale 1, reutiliza el .deb más reciente de dist/
#
# El script pide la contraseña de sudo en la Pi para desinstalar/instalar.
#
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd -- "${SCRIPT_DIR}/.." && pwd)"
RASPI_HOST="${RASPI_HOST:-faci@faci-pi-zero.local}"
VERSION="${VERSION:-0.1.2}"
PLATFORMS="${PLATFORMS:-linux/arm64}"
SKIP_BUILD="${SKIP_BUILD:-0}"

SSH_OPTS=(-o ConnectTimeout=10)
if [[ -t 0 ]]; then
  SSH_OPTS+=(-t)
fi

echo "→ Destino: ${RASPI_HOST}"

if [[ "$SKIP_BUILD" != "1" ]]; then
  echo "→ Compilando .deb ${VERSION} para ${PLATFORMS} ..."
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
(cd "$REPO_ROOT" && ./scripts/copy_and_install_in_raspi.sh "$RASPI_HOST")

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
