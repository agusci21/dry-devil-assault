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

# El SDK se descarga del mirror oficial de Google (mismo commit que el tag de
# GitHub) y GitHub queda como fallback. En redes donde GitHub limita el ancho
# de banda, el clone directo se corta a mitad (`RPC failed; curl 92 ... CANCEL`,
# `early EOF`) y el build muere. Se fuerza HTTP/1.1 (más estable que HTTP/2 en
# enlaces flojos), se reintenta con espera creciente y el clone bueno se guarda
# en una caché de BuildKit para no volver a bajarlo ~220 MB si se invalida la
# capa (p. ej. al moverse el tag `debian:bookworm-slim`).
RUN --mount=type=cache,target=/var/cache/flutter-sdk,sharing=locked \
    set -eu; \
    cache=/var/cache/flutter-sdk; \
    git config --global http.version HTTP/1.1; \
    git config --global http.postBuffer 524288000; \
    git config --global http.lowSpeedLimit 1000; \
    git config --global http.lowSpeedTime 300; \
    export GIT_TERMINAL_PROMPT=0; \
    if [ ! -d "$cache/repo/.git" ] || \
       [ "$(git -C "$cache/repo" describe --tags --exact-match 2>/dev/null || true)" != "$FLUTTER_VERSION" ]; then \
      rm -rf "$cache/repo" "$cache/tmp"; \
      ok=0; \
      for src in \
        https://flutter.googlesource.com/mirrors/flutter \
        https://github.com/flutter/flutter.git; do \
        for attempt in 1 2 3; do \
          rm -rf "$cache/tmp"; \
          if git clone --depth 1 --single-branch \
               --branch "$FLUTTER_VERSION" "$src" "$cache/tmp"; then \
            mv "$cache/tmp" "$cache/repo"; ok=1; break 2; \
          fi; \
          echo "clone de $src falló (intento $attempt); reintentando ..." >&2; \
          sleep $((attempt * 10)); \
        done; \
      done; \
      [ "$ok" = 1 ]; \
    fi; \
    rm -rf /opt/flutter; \
    cp -a "$cache/repo" /opt/flutter
ENV PATH="/opt/flutter/bin:/opt/flutter/bin/cache/dart-sdk/bin:${PATH}"

# Capa separada: el primer arranque del tool (muy lento bajo QEMU) queda
# cacheado con independencia de la descarga de artefactos del engine. Los
# artefactos del engine también se descargan de Google: se reintenta por si la
# red se corta a mitad.
RUN flutter config --no-analytics
RUN set -eu; \
    for attempt in 1 2 3 4; do \
      if flutter precache --linux; then exit 0; fi; \
      echo "flutter precache falló (intento $attempt); reintentando ..." >&2; \
      sleep $((attempt * 15)); \
    done; \
    exit 1

WORKDIR /app
COPY pubspec.yaml pubspec.lock ./
RUN flutter pub get
COPY . .
RUN flutter build linux --release

# Servidor de control headless: mismo código que la app, sin Flutter ni
# display. Se empaqueta como dry-devil-control.service.
RUN dart compile exe tool/control/main.dart -o /app/build/dry_devil_control

# Aprovisionamiento headless de la API por WiFi para firstboot y scripts de
# campo. Comparte la caja Hive con la app y con dry_devil_control.
RUN dart compile exe tool/provision/main.dart -o /app/build/dry_devil_provision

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
COPY --from=build /app/build/dry_devil_provision /pkg/opt/dry_devil/dry_devil_provision

# Terminal por Bluetooth: el daemon se empaqueta como binario ejecutable en
# /usr/local/sbin. El .deb incluye además la unit, el drop-in --compat y los
# scripts de campo (empaquetados desde packaging/).
COPY scripts/bt/btshell.py /pkg/usr/local/sbin/dry-devil-btshell
RUN chmod 0755 /pkg/usr/local/sbin/dry-devil-btshell \
      /pkg/usr/local/sbin/dry-devil-*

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
