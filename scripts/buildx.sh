#!/usr/bin/env bash
#
# Construye el .deb para las arquitecturas objetivo usando Docker Buildx.
#
# Variables de entorno:
#   VERSION    versión del paquete (por defecto 0.1.2)
#   PLATFORMS  lista de plataformas (por defecto linux/amd64,linux/arm64)
#   OUTPUT_DIR directorio de salida (por defecto dist)
#
set -euo pipefail

VERSION="${VERSION:-0.1.2}"
PLATFORMS="${PLATFORMS:-linux/amd64,linux/arm64}"
OUTPUT_DIR="${OUTPUT_DIR:-dist}"

mkdir -p "$OUTPUT_DIR"

echo "Construyendo .deb v${VERSION} para ${PLATFORMS} ..."

docker buildx build \
  --platform "${PLATFORMS}" \
  --build-arg "VERSION=${VERSION}" \
  --target export \
  --output "type=local,dest=${OUTPUT_DIR}" \
  .

echo "Paquetes generados:"
find "$OUTPUT_DIR" -name '*.deb' -print
