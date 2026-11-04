# syntax=docker/dockerfile:1
#
# Construye la app Flutter Linux y la empaqueta en un .deb multi-arquitectura
# (amd64 / arm64). Se usa con `docker buildx` (ver scripts/buildx.sh).
#
# Flutter no soporta cross-compilar x64 -> arm64 (issue #74929), así que arm64
# se compila en un contenedor arm64 emulado con QEMU. Para amortizar la
# emulación, la versión de Flutter queda FIJADA (cache estable) y el SDK vive
# en capas propias que BuildKit reutiliza entre builds: solo se re-ejecuta
# `flutter build linux` cuando cambia el código.

# ---------------------------------------------------------------------------
# Build: compila la app Flutter Linux (release)
# ---------------------------------------------------------------------------
FROM debian:bookworm-slim AS build
# Fijada a la versión del host para que la capa del SDK sea reproducible y no
# se invalide cuando se mueve el branch "stable". Sobrescríbela con:
#   --build-arg FLUTTER_VERSION=...
ARG FLUTTER_VERSION=3.47.5

ENV DEBIAN_FRONTEND=noninteractive
RUN apt-get update && apt-get install -y --no-install-recommends \
      git curl ca-certificates unzip xz-utils \
      clang cmake ninja-build pkg-config \
      libgtk-3-dev liblzma-dev libstdc++-12-dev \
    && rm -rf /var/lib/apt/lists/*

RUN git clone --depth 1 --branch "${FLUTTER_VERSION}" \
      https://github.com/flutter/flutter.git /opt/flutter
ENV PATH="/opt/flutter/bin:/opt/flutter/bin/cache/dart-sdk/bin:${PATH}"

# Capa separada: el primer arranque del tool (muy lento bajo QEMU) queda
# cacheado con independencia de la descarga de artefactos del engine.
RUN flutter config --no-analytics
RUN flutter precache --linux

WORKDIR /app
COPY pubspec.yaml pubspec.lock ./
RUN flutter pub get
COPY . .
RUN flutter build linux --release

# Servidor de control headless: mismo código que la app, sin Flutter ni
# display. Se empaqueta como dry-devil-control.service.
RUN dart compile exe tool/control/main.dart -o /app/build/dry_devil_control

# ---------------------------------------------------------------------------
# Package: monta la estructura del .deb y lo genera
# ---------------------------------------------------------------------------
FROM debian:bookworm-slim AS package
ARG VERSION=0.1.2
ARG TARGETARCH

# `hashcat` y `hcxtools` se instalan aquí solo para validar que existen en
# bookworm al construir el .deb (no se copian al paquete: el runtime los trae
# como Depends/Recommends de Debian). Versiones verificadas en bookworm:
# hashcat 6.2.6+ds1-1 y hcxtools 6.2.7-2.
RUN apt-get update && apt-get install -y --no-install-recommends \
      dpkg-dev hashcat hcxtools \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /pkg
COPY packaging/ /pkg/
RUN mkdir -p /pkg/opt/dry_devil
COPY --from=build /app/build/linux/*/release/bundle/ /pkg/opt/dry_devil/
COPY --from=build /app/build/dry_devil_control /pkg/opt/dry_devil/dry_devil_control

RUN sed -i "s/__VERSION__/${VERSION}/g; s/__ARCH__/${TARGETARCH}/g" \
      /pkg/DEBIAN/control \
 && dpkg-deb --build /pkg "/dry_devil_${VERSION}_${TARGETARCH}.deb"

# ---------------------------------------------------------------------------
# Export: stage mínimo que expone únicamente el .deb
# ---------------------------------------------------------------------------
FROM scratch AS export
ARG VERSION=0.1.2
ARG TARGETARCH
COPY --from=package "/dry_devil_${VERSION}_${TARGETARCH}.deb" /
