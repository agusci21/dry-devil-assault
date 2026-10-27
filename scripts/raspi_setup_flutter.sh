#!/usr/bin/env bash
#
# Prepara la Raspberry Pi para depurar Dry Devil con Flutter Linux desktop.
#
# Lo lanza el portátil (una sola vez) con:
#   ./scripts/raspi_debug.sh setup-flutter
#
# Instala las dependencias de compilación, clona el SDK de Flutter en
# ~/flutter (fijado a la misma versión que el portátil), descarga los
# artefactos Linux y comprueba que el dispositivo 'linux' aparece.
#
# Variables:
#   RASPI_FLUTTER_VERSION  versión a instalar (la pasa el script local)
#   RASPI_FLUTTER_DIR      destino del SDK (por defecto ~/flutter)
#
set -euo pipefail

VERSION="${RASPI_FLUTTER_VERSION:-stable}"
FLUTTER_DIR="${RASPI_FLUTTER_DIR:-${HOME}/flutter}"

info() { printf '→ %s\n' "$*"; }
warn() { printf '⚠ %s\n' "$*" >&2; }
die() { printf '✗ %s\n' "$*" >&2; exit 1; }

info "Preparando Flutter ${VERSION} en $(hostname) ($(uname -m))…"

# 1. Espacio en disco. El SDK + artefactos ocupan varios GB.
available_mb="$(df -Pm "${HOME}" | awk 'NR==2 {print $4}')"
if [[ -n "${available_mb}" && "${available_mb}" -lt 4096 ]]; then
  warn "Quedan ${available_mb} MB libres en ${HOME}; Flutter suele necesitar ~4 GB."
  warn "Libera espacio antes de continuar si la instalación falla."
fi

# 2. Dependencias del toolchain Linux de Flutter.
missing=()
for cmd in clang cmake ninja pkg-config git curl unzip; do
  command -v "${cmd}" >/dev/null 2>&1 || missing+=("${cmd}")
done
if ! pkg-config --exists gtk+-3.0 2>/dev/null; then
  missing+=("gtk3")
fi
if ! pkg-config --exists lzma 2>/dev/null; then
  missing+=("lzma")
fi

if [[ ${#missing[@]} -gt 0 ]]; then
  info "Faltan dependencias (${missing[*]}). Instalando con apt-get…"
  sudo -v || die "Se necesita sudo para instalar las dependencias."
  sudo apt-get update
  sudo apt-get install -y --no-install-recommends \
    git curl ca-certificates unzip xz-utils \
    clang cmake ninja-build pkg-config \
    libgtk-3-dev liblzma-dev
else
  info "Dependencias de compilación ya presentes."
fi

# 3. SDK de Flutter, fijado a la versión del portátil.
find_existing_flutter() {
  local candidate
  for candidate in \
    "${FLUTTER_DIR}/bin/flutter" \
    "$(command -v flutter 2>/dev/null || true)" \
    "${HOME}/flutter/bin/flutter" \
    "${HOME}/development/flutter/bin/flutter" \
    "/opt/flutter/bin/flutter" \
    "/usr/local/flutter/bin/flutter"; do
    if [[ -n "${candidate}" && -x "${candidate}" ]]; then
      printf '%s\n' "${candidate}"
      return 0
    fi
  done
  return 1
}

FLUTTER_BIN=""
existing_flutter="$(find_existing_flutter || true)"
if [[ -n "${existing_flutter}" ]]; then
  existing_dir="$(cd -- "$(dirname -- "${existing_flutter}")/.." && pwd)"
  installed_version="$("${existing_flutter}" --version 2>/dev/null | awk 'NR==1 {print $2}')"
  if [[ "${VERSION}" == "stable" || "${installed_version}" == "${VERSION}" ]]; then
    FLUTTER_DIR="${existing_dir}"
    FLUTTER_BIN="${existing_flutter}"
    info "Reutilizando el SDK existente en ${FLUTTER_DIR} (${installed_version})."
  elif [[ "${existing_dir}" == "${FLUTTER_DIR}" ]]; then
    warn "Hay Flutter ${installed_version} en ${FLUTTER_DIR}, pero el portátil usa ${VERSION}."
    warn "Se reutiliza porque está en el destino. Si el hot reload falla, bórralo y repite:"
    warn "  rm -rf ${FLUTTER_DIR} && ./scripts/raspi_debug.sh setup-flutter"
    FLUTTER_BIN="${existing_flutter}"
  else
    warn "Hay Flutter ${installed_version} en ${existing_dir}; se instalará ${VERSION}"
    warn "en ${FLUTTER_DIR} para que coincida con el portátil."
  fi
fi

if [[ -z "${FLUTTER_BIN}" ]]; then
  if [[ -x "${FLUTTER_DIR}/bin/flutter" ]]; then
    FLUTTER_BIN="${FLUTTER_DIR}/bin/flutter"
    info "Reutilizando el SDK existente en ${FLUTTER_DIR}."
  elif [[ -d "${FLUTTER_DIR}" ]]; then
    die "${FLUTTER_DIR} existe pero no contiene bin/flutter. Muévelo o define RASPI_FLUTTER_DIR."
  else
    info "Clonando Flutter ${VERSION} en ${FLUTTER_DIR} (descarga grande, puede tardar)…"
    if ! git clone --depth 1 --branch "${VERSION}" \
      https://github.com/flutter/flutter.git "${FLUTTER_DIR}"; then
      die "No se pudo clonar la versión '${VERSION}'. Prueba con RASPI_FLUTTER_VERSION=stable."
    fi
    FLUTTER_BIN="${FLUTTER_DIR}/bin/flutter"
  fi
fi

# 4. Configuración y artefactos Linux (arm64).
info "Configurando Flutter (sin telemetría, Linux desktop activado)…"
"${FLUTTER_BIN}" config --no-analytics >/dev/null
"${FLUTTER_BIN}" config --enable-linux-desktop >/dev/null

info "Descargando artefactos del engine Linux (flutter precache --linux)…"
"${FLUTTER_BIN}" precache --linux

if [[ -n "${RASPI_REMOTE_DIR:-}" && -f "${RASPI_REMOTE_DIR}/pubspec.yaml" ]]; then
  info "Resolviendo dependencias del proyecto (flutter pub get)…"
  if ! (cd "${RASPI_REMOTE_DIR}" && "${FLUTTER_BIN}" pub get); then
    warn "flutter pub get falló. Revisa la conexión a Internet y vuelve a ejecutarlo."
  fi
fi

# 5. Comprobaciones finales.
echo
info "Versión instalada:"
"${FLUTTER_BIN}" --version | head -n 4

echo
info "Dispositivos Flutter disponibles:"
if ! timeout 90 "${FLUTTER_BIN}" devices; then
  warn "No se pudo listar dispositivos. Revisa 'flutter doctor -v'."
fi

echo
if ! printf '%s\n' "${PATH}" | grep -q "${FLUTTER_DIR}/bin"; then
  warn "Añade Flutter al PATH para usarlo en una shell normal:"
  echo "  echo 'export PATH=\"${FLUTTER_DIR}/bin:\$PATH\"' >> ~/.bashrc"
fi
info "Los scripts de depuración lo autodetectan; no es obligatorio para VS Code."

swap_kb="$(awk '/SwapTotal/ {print $2}' /proc/meminfo 2>/dev/null || echo 0)"
if [[ "${swap_kb}" -lt 524288 ]]; then
  echo
  warn "Swap actual: $((swap_kb / 1024)) MB. En una Zero 2 W conviene ampliarla para compilar:"
  echo "  sudo fallocate -l 2G /swapfile.drydevil && sudo chmod 600 /swapfile.drydevil"
  echo "  sudo mkswap /swapfile.drydevil && sudo swapon /swapfile.drydevil"
fi

echo
info "Listo. Vuelve al portátil y ejecuta: ./scripts/raspi_debug.sh doctor"
