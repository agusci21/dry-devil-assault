#!/usr/bin/env bash
#
# Construye el .deb para las arquitecturas objetivo usando Docker Buildx.
#
# Variables de entorno:
#   VERSION    versión del paquete. OPCIONAL: si no se define (o está vacía) se
#              autogenera una única vez para todas las plataformas del build
#              como `<base pubspec>+<UTC stamp>.g<hash12>`, es decir:
#                0.1.2+20260101T120000Z.g0123456789ab
#              donde <base pubspec> es la `version:` del pubspec sin build
#              number, <UTC stamp> es YYYYMMDDThhmmssZ y <hash12> es el hash
#              determinista del contenido de `lib/` + `pubspec.yaml` +
#              `pubspec.lock`.
#              Definirla a mano la usa literal (sin stamp ni hash): el deploy
#              volverá a instalar siempre, porque no hay `.g<hash>` que
#              comparar contra el paquete instalado.
#   PLATFORMS  lista de plataformas (por defecto linux/amd64,linux/arm64)
#   OUTPUT_DIR directorio de salida (por defecto dist)
#
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/version.sh
source "${SCRIPT_DIR}/lib/version.sh"

PLATFORMS="${PLATFORMS:-linux/amd64,linux/arm64}"
OUTPUT_DIR="${OUTPUT_DIR:-dist}"

# VERSION es opcional: si no viene del entorno, se calcula una sola vez para
# todo el build multiarch (mismo stamp y hash en todas las plataformas).
if [[ -z "${VERSION:-}" ]]; then
  VERSION="$(dd_package_version)" || {
    echo "buildx.sh: no se pudo autogenerar VERSION" >&2
    exit 1
  }
  if [[ -z "$VERSION" ]]; then
    echo "buildx.sh: VERSION autogenerada vacía" >&2
    exit 1
  fi
fi

# Caracteres válidos de versión Debian (sin espacios ni '/'), para que el
# control del .deb y el nombre del fichero sean válidos.
if [[ ! "$VERSION" =~ ^[A-Za-z0-9.+~:-]+$ ]]; then
  echo "buildx.sh: VERSION inválida: '${VERSION}'" >&2
  echo "buildx.sh: solo se permiten letras, dígitos y los caracteres . + ~ : -" >&2
  exit 1
fi

HASH="$(dd_hash_from_version "$VERSION")"

# Preflight del control del paquete: `dpkg-deb` no admite comentarios `#` en
# DEBIAN/control (falla con "field name '#' must be followed by colon"). Se
# valida aquí para no descubrirlo tras un build arm64 de varios minutos.
CONTROL_FILE="${SCRIPT_DIR}/../packaging/DEBIAN/control"
if [[ ! -f "$CONTROL_FILE" ]]; then
  echo "buildx.sh: no existe ${CONTROL_FILE}" >&2
  exit 1
fi
if grep -qE '^[[:space:]]*#' "$CONTROL_FILE"; then
  echo "buildx.sh: ${CONTROL_FILE} contiene líneas comentadas con '#'." >&2
  echo "buildx.sh: dpkg-deb no las admite; movelas a docs/ o a un comentario del Dockerfile." >&2
  exit 1
fi

mkdir -p "$OUTPUT_DIR"

echo "Construyendo .deb v${VERSION} para ${PLATFORMS} ..."

docker buildx build \
  --platform "${PLATFORMS}" \
  --build-arg "VERSION=${VERSION}" \
  --target export \
  --output "type=local,dest=${OUTPUT_DIR}" \
  .

echo "Versión: ${VERSION}"
echo "Hash: ${HASH:-<ninguno (VERSION fijada a mano)>}"

echo "Paquetes generados:"
find "$OUTPUT_DIR" -name '*.deb' -print
