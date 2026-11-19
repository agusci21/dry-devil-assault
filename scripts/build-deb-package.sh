#!/usr/bin/env bash
#
# Compila el .deb de Dry Devil para una o ambas arquitecturas objetivo, con
# Docker/buildx (multiarch) o de forma nativa en el host, sin Docker.
#
# Uso:
#   ./scripts/build-deb-package.sh
#   ./scripts/build-deb-package.sh --platforms linux/arm64
#   ./scripts/build-deb-package.sh --platforms=linux/amd64 --native
#   ./scripts/build-deb-package.sh --platforms=linux/amd64,linux/arm64 --version 1.2.3
#   PLATFORMS=linux/arm64 VERSION=1.2.3 ./scripts/build-deb-package.sh
#
# Opciones:
#   -h, --help           muestra esta ayuda y sale
#   --platforms <csv>    plataformas separadas por coma; sólo se aceptan
#                        linux/amd64 y linux/arm64
#   --version <v>        versión del paquete; si se omite se autogenera
#                        `<base pubspec>+<UTC stamp>.g<hash12>`
#   --native             compila en el host, sin Docker (sólo si la plataforma
#                        pedida es la del host)
#   --docker             compila con Docker/buildx
#
# Variables:
#   PLATFORMS  igual que --platforms (la opción manda si se pasan ambas).
#              Sólo linux/amd64 y linux/arm64; cualquier otra cosa es error.
#   VERSION    igual que --version.
#
# Nativo o Docker:
#   Se detecta la arquitectura del host con `dpkg --print-architecture` y, si
#   no está, con `uname -m` (x86_64/amd64 -> amd64, aarch64/arm64 -> arm64).
#   Si la arquitectura del host está entre las elegidas (una o varias):
#     --native  build nativo (Flutter, dart compile y dpkg-deb en el host);
#               si elegiste otras, se omiten con un aviso (no hay
#               cross-compile x64 <-> arm64);
#     --docker  buildx de todas;
#     sin flag y con TTY: menú "Nativo (sólo <host>)" / "Docker (todas)";
#               cancelar (q/ESC) no compila y sale con 3;
#     sin flag y sin TTY: buildx, avisando que se puede forzar --native.
#   Si la arquitectura del host NO está entre las elegidas, se usa Docker:
#   `--native` en ese caso es un error (haría falta Docker/QEMU o compilar en
#   la arquitectura destino).
#   `--native` y `--docker` juntos es un error de uso.
#
# Interactivo (TTY):
#   Si no se definió PLATFORMS ni --platforms, se muestra un menú de selección
#   múltiple con las dos arquitecturas marcadas por defecto. Espacio alterna,
#   Enter confirma y q/ESC cancela. Cancelar no compila y sale con 3 (Ctrl-C:
#   130).
#   Si PLATFORMS/--platforms está definido, no se pregunta la arquitectura: se
#   usa tal cual (el menú Nativo/Docker sí puede aparecer si coincide con el
#   host y no se pasó --native ni --docker).
#
# Sin TTY:
#   No se muestra ningún menú. Se usa PLATFORMS si está definida; si no, el
#   default linux/amd64,linux/arm64 (ambas plataformas), avisando por stderr
#   con `⚠ sin TTY: ...`.
#
# Prerequisitos del build nativo (no se instalan solos):
#   flutter, dart, dpkg-deb, cmake, ninja, pkg-config, clang, libgtk-3-dev y
#   liblzma-dev. Debian/Ubuntu:
#     sudo apt-get install clang cmake ninja-build pkg-config \
#       libgtk-3-dev liblzma-dev dpkg-dev
#
# Ejemplos:
#   # Menú interactivo (TTY) y compilación de lo elegido.
#   ./scripts/build-deb-package.sh
#
#   # Nativo en este host, sin Docker (amd64 sobre amd64).
#   ./scripts/build-deb-package.sh --platforms=linux/amd64 --native
#
#   # Sólo Raspberry Pi, versión fijada a mano (Docker/QEMU).
#   ./scripts/build-deb-package.sh --platforms linux/arm64 --version 0.1.2
#
#   # CI sin TTY: ambas plataformas con el default.
#   ./scripts/build-deb-package.sh </dev/null
#
#   # Fuerza una plataforma por entorno.
#   PLATFORMS=linux/amd64 ./scripts/build-deb-package.sh
#
# Resultado:
#   Lista de forma recursiva los .deb de dist/ ordenados por mtime, con los más
#   nuevos al final y tamaño legible. Sale 0 sólo si hay al menos un .deb nuevo
#   y termina con la línea de máquina `status=built platforms=<csv>`; si no hay
#   ningún paquete nuevo, imprime `status=error` y sale con 1.
#
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd -- "${SCRIPT_DIR}/.." && pwd)"
# shellcheck source=lib/tui.sh
source "${SCRIPT_DIR}/lib/tui.sh"
# shellcheck source=lib/version.sh
source "${SCRIPT_DIR}/lib/version.sh"

DIST_DIR="${REPO_ROOT}/dist"
PLATFORMS="${PLATFORMS:-}"
VERSION="${VERSION:-}"
platforms_csv=""
mode_flag=""
mode=""
host_arch=""
host_platform=""
single_platform=""

info() { printf '→ %s\n' "$*"; }
warn() { printf '⚠ %s\n' "$*" >&2; }
die() { printf '✗ %s\n' "$*" >&2; exit 1; }

usage() {
  awk 'NR == 1 { next } /^#/ { sub(/^# ?/, ""); print; next } { exit }' "${BASH_SOURCE[0]}"
}

# Valida y normaliza una lista de plataformas. Deja el CSV canónico (sin
# espacios y sin duplicados, en el orden recibido) en `platforms_csv`.
normalize_platforms() {
  local raw="$1" item
  local -a parts=()

  platforms_csv=""
  if [[ -z "$raw" ]]; then
    die "PLATFORMS vacía: usá linux/amd64 y/o linux/arm64"
  fi

  IFS=',' read -r -a parts <<<"$raw"
  for item in "${parts[@]}"; do
    item="${item#"${item%%[![:space:]]*}"}"
    item="${item%"${item##*[![:space:]]}"}"
    case "$item" in
      linux/amd64 | linux/arm64) ;;
      *)
        printf '✗ plataforma no soportada: %q\n' "$item" >&2
        printf '  sólo se aceptan linux/amd64 y linux/arm64\n' >&2
        exit 1
        ;;
    esac
    case ",${platforms_csv}," in
      *",${item},"*) ;;
      *) platforms_csv="${platforms_csv:+${platforms_csv},}${item}" ;;
    esac
  done

  if [[ -z "$platforms_csv" ]]; then
    die "PLATFORMS vacía: usá linux/amd64 y/o linux/arm64"
  fi
}

# Menú multi de arquitecturas. Cada etiqueta empieza por la plataforma Buildx,
# así que se toma el primer token. Una salida vacía significa cancelación.
select_platforms_interactive() {
  local -a selected=()
  local opt sel_txt="" sel_rc=0

  sel_txt="$(dd_tui_select_multi \
    "Arquitecturas para el .deb" \
    "linux/amd64 (x86_64)" \
    "linux/arm64 (aarch64 / Raspberry Pi)")" || sel_rc=$?

  if (( sel_rc == 2 )); then
    die "no hay terminal interactiva para el menú"
  fi
  if (( sel_rc != 0 )) || [[ -z "$sel_txt" ]]; then
    warn "cancelado"
    case "$sel_rc" in
      3 | 130 | 143) exit "$sel_rc" ;;
      *) exit 1 ;;
    esac
  fi

  mapfile -t selected <<<"$sel_txt"

  platforms_csv=""
  for opt in "${selected[@]}"; do
    platforms_csv="${platforms_csv:+${platforms_csv},}${opt%% *}"
  done
  normalize_platforms "$platforms_csv"
}

# Arquitectura del host: dpkg manda; si no está, uname -m. Vacía si no se
# reconoce (se trata como "no coincide con el host").
detect_host_arch() {
  local arch=""

  if command -v dpkg >/dev/null 2>&1; then
    arch="$(dpkg --print-architecture 2>/dev/null || true)"
  fi
  if [[ -z "$arch" ]]; then
    case "$(uname -m 2>/dev/null || true)" in
      x86_64 | amd64) arch="amd64" ;;
      aarch64 | arm64) arch="arm64" ;;
      *) arch="" ;;
    esac
  fi
  printf '%s\n' "$arch"
}

# Ejecuta un paso del build nativo; si falla, lo reporta y devuelve 1.
native_do() {
  local label="$1" rc=0
  shift
  info "$label"
  "$@" || rc=$?
  if (( rc != 0 )); then
    printf '✗ %s falló (rc=%d)\n' "$label" "$rc" >&2
    return 1
  fi
  return 0
}

# Build nativo (sin Docker): replica las etapas build+package del Dockerfile.
# Recibe la arquitectura Debian ya validada (amd64 o arm64).
build_native() {
  local arch="$1"
  local cmd
  local bundle_dir="" staging="" flutter_ver="" dpkg_help=""
  local -a need=(flutter dart dpkg-deb cmake ninja pkg-config clang)
  local -a missing=()

  for cmd in "${need[@]}"; do
    command -v "$cmd" >/dev/null 2>&1 || missing+=("$cmd")
  done
  if (( ${#missing[@]} > 0 )); then
    printf '✗ faltan prerequisitos del build nativo: %s\n' "${missing[*]}" >&2
    printf '  Debian/Ubuntu: sudo apt-get install clang cmake ninja-build \\\n' >&2
    printf '    pkg-config libgtk-3-dev liblzma-dev dpkg-dev\n' >&2
    printf '  flutter/dart: instalá el SDK 3.47.5 y dejalo en PATH\n' >&2
    return 1
  fi
  if ! pkg-config --exists gtk+-3.0; then
    printf '✗ falta GTK 3 de desarrollo (pkg-config --exists gtk+-3.0 falla)\n' >&2
    printf '  sudo apt-get install libgtk-3-dev\n' >&2
    return 1
  fi
  if ! pkg-config --exists liblzma; then
    printf '✗ falta liblzma de desarrollo (pkg-config --exists liblzma falla)\n' >&2
    printf '  sudo apt-get install liblzma-dev\n' >&2
    return 1
  fi

  flutter_ver="$(flutter --version 2>/dev/null | awk 'NR == 1 { print $2 }' || true)"
  if [[ -n "$flutter_ver" && "$flutter_ver" != "3.47.5" ]]; then
    warn "flutter ${flutter_ver} distinto de 3.47.5 (versión fijada en el Dockerfile); el .deb puede diferir"
  fi

  if [[ -z "$VERSION" ]]; then
    if ! VERSION="$(dd_package_version "$REPO_ROOT")" || [[ -z "$VERSION" ]]; then
      printf '✗ no se pudo autogenerar VERSION\n' >&2
      return 1
    fi
  fi
  if [[ ! "$VERSION" =~ ^[A-Za-z0-9.+~:-]+$ ]]; then
    printf "✗ VERSION inválida: '%s'\n" "$VERSION" >&2
    printf '  sólo se permiten letras, dígitos y los caracteres . + ~ : -\n' >&2
    return 1
  fi

  cd "$REPO_ROOT" || return 1

  native_do "flutter pub get" flutter pub get || return 1
  native_do "flutter build linux --release" flutter build linux --release || return 1

  mkdir -p build/native || return 1
  native_do "dart compile exe tool/control/main.dart" \
    dart compile exe tool/control/main.dart -o build/native/dry_devil_control || return 1
  native_do "dart compile exe tool/provision/main.dart" \
    dart compile exe tool/provision/main.dart -o build/native/dry_devil_provision || return 1

  case "$arch" in
    amd64) bundle_dir="build/linux/x64/release/bundle" ;;
    arm64) bundle_dir="build/linux/arm64/release/bundle" ;;
  esac
  if [[ ! -d "$bundle_dir" ]]; then
    bundle_dir="$(find build/linux -type d -path '*/release/bundle' -print -quit 2>/dev/null || true)"
  fi
  if [[ -z "$bundle_dir" || ! -d "$bundle_dir" ]]; then
    printf '✗ no se encontró el bundle de Flutter en build/linux\n' >&2
    return 1
  fi

  staging="$(mktemp -d)" || return 1
  # El trap EXIT corre cuando el subshell termina, después de que las variables
  # `local` de esta función salieron de scope: la ruta debe vivir en una global.
  _native_staging="$staging"
  trap 'rm -rf -- "${_native_staging:-}"' EXIT

  native_do "copiar packaging/" cp -a packaging/. "$staging/" || return 1
  mkdir -p "$staging/opt/dry_devil" || return 1
  native_do "copiar el bundle de Flutter" cp -a "$bundle_dir/." "$staging/opt/dry_devil/" || return 1
  native_do "empaquetar dry_devil_control" \
    install -m 0755 build/native/dry_devil_control "$staging/opt/dry_devil/dry_devil_control" || return 1
  native_do "empaquetar dry_devil_provision" \
    install -m 0755 build/native/dry_devil_provision "$staging/opt/dry_devil/dry_devil_provision" || return 1
  mkdir -p "$staging/usr/local/sbin" || return 1
  native_do "empaquetar dry-devil-btshell" \
    install -m 0755 scripts/bt/btshell.py "$staging/usr/local/sbin/dry-devil-btshell" || return 1
  if [[ -d "$staging/usr/local/sbin" ]]; then
    chmod 0755 "$staging/usr/local/sbin/"dry-devil-* 2>/dev/null || true
  fi

  native_do "fijar VERSION/ARCH en DEBIAN/control" \
    sed -i "s/__VERSION__/${VERSION}/g; s/__ARCH__/${arch}/g" "$staging/DEBIAN/control" || return 1

  mkdir -p "$DIST_DIR" || return 1
  dpkg_help="$(dpkg-deb --help 2>&1 || true)"
  if [[ "$dpkg_help" == *--root-owner-group* ]]; then
    native_do "dpkg-deb --root-owner-group --build" \
      dpkg-deb --root-owner-group --build "$staging" "${DIST_DIR}/dry_devil_${VERSION}_${arch}.deb" || return 1
  else
    native_do "dpkg-deb --build" \
      dpkg-deb --build "$staging" "${DIST_DIR}/dry_devil_${VERSION}_${arch}.deb" || return 1
  fi

  info "paquete: dist/dry_devil_${VERSION}_${arch}.deb"
}

# Emite "<mtime>\t<ruta absoluta>" de cada .deb bajo dist/, ordenado por mtime
# ascendente (el más nuevo al final). Tolera que dist/ no exista.
deb_entries() {
  local f
  if [[ ! -d "$DIST_DIR" ]]; then
    return 0
  fi
  while IFS= read -r -d '' f; do
    printf '%s\t%s\n' "$(stat -c '%Y' -- "$f" 2>/dev/null || printf '0')" "$f"
  done < <(find "$DIST_DIR" -type f -name '*.deb' -print0 2>/dev/null) |
    sort -t $'\t' -k1,1n -k2,2
}

while (( $# > 0 )); do
  case "$1" in
    -h | --help)
      usage
      exit 0
      ;;
    --platforms)
      if (( $# < 2 )); then
        printf '✗ --platforms necesita un valor\n' >&2
        usage >&2
        exit 2
      fi
      PLATFORMS="$2"
      shift 2
      ;;
    --platforms=*)
      PLATFORMS="${1#*=}"
      shift
      ;;
    --version)
      if (( $# < 2 )); then
        printf '✗ --version necesita un valor\n' >&2
        usage >&2
        exit 2
      fi
      VERSION="$2"
      shift 2
      ;;
    --version=*)
      VERSION="${1#*=}"
      shift
      ;;
    --native)
      if [[ "$mode_flag" == "docker" ]]; then
        printf '✗ --native y --docker son excluyentes\n' >&2
        usage >&2
        exit 2
      fi
      mode_flag="native"
      shift
      ;;
    --docker)
      if [[ "$mode_flag" == "native" ]]; then
        printf '✗ --native y --docker son excluyentes\n' >&2
        usage >&2
        exit 2
      fi
      mode_flag="docker"
      shift
      ;;
    *)
      printf '✗ argumento no reconocido: %s\n' "$1" >&2
      usage >&2
      exit 2
      ;;
  esac
done

# Resolución de plataformas: explícita, menú si hay TTY, o default sin TTY.
# La validación ocurre antes de tocar docker para fallar rápido.
if [[ -n "$PLATFORMS" ]]; then
  normalize_platforms "$PLATFORMS"
  info "plataformas: ${platforms_csv}"
elif [[ -t 0 && -t 2 ]]; then
  select_platforms_interactive
  info "plataformas: ${platforms_csv}"
else
  platforms_csv="linux/amd64,linux/arm64"
  warn "sin TTY: se compilan ambas plataformas (${platforms_csv}); usá PLATFORMS o --platforms para elegir"
fi

# Nativo sólo puede compilar para la arquitectura del host: es Flutter nativo,
# no hay cross-compile x64 -> arm64 (flutter/flutter#74929).
host_arch="$(detect_host_arch)"
if [[ -n "$host_arch" ]]; then
  host_platform="linux/${host_arch}"
fi
single_platform=""
if [[ "$platforms_csv" != *,* ]]; then
  single_platform="$platforms_csv"
fi

host_selected=0
if [[ -n "$host_platform" ]]; then
  case ",${platforms_csv}," in
    *",${host_platform},"*) host_selected=1 ;;
  esac
fi

if (( host_selected )); then
  case "$mode_flag" in
    native)
      # Nativo no hace cross-compile: si el operador eligió también otras
      # arquitecturas, se compila sólo la del host y se avisa.
      if [[ -z "$single_platform" ]]; then
        warn "nativo: no hay cross-compile; se compila sólo ${host_platform} y se omite el resto de ${platforms_csv}"
        platforms_csv="$host_platform"
        single_platform="$host_platform"
      fi
      mode="native"
      ;;
    docker)
      mode="docker"
      ;;
    *)
      if dd_tui_available; then
        sel_rc=0
        if [[ -z "$single_platform" ]]; then
          sel="$(dd_tui_select_one \
            "Compilar ${platforms_csv} (host: ${host_arch})" \
            "Nativo (sólo ${host_platform}, sin Docker)" \
            "Docker/buildx (todas: ${platforms_csv})")" || sel_rc=$?
        else
          sel="$(dd_tui_select_one "Compilar ${platforms_csv} en ${host_arch}" \
            "Nativo (sin Docker)" "Docker (buildx)")" || sel_rc=$?
        fi
        if (( sel_rc != 0 )); then
          if (( sel_rc == 3 )); then
            warn "cancelado"
            exit 3
          fi
          exit "$sel_rc"
        fi
        case "$sel" in
          Nativo*)
            mode="native"
            if [[ -z "$single_platform" ]]; then
              warn "nativo: no hay cross-compile; se compila sólo ${host_platform} y se omite el resto de ${platforms_csv}"
              platforms_csv="$host_platform"
              single_platform="$host_platform"
            fi
            ;;
          *)
            mode="docker"
            ;;
        esac
      else
        mode="docker"
        warn "sin TTY: se usa Docker (buildx); forzá --native para compilar en el host"
      fi
      ;;
  esac
else
  if [[ "$mode_flag" == "native" ]]; then
    if [[ -z "$single_platform" ]]; then
      die "--native compila sólo la arquitectura del host (${host_platform:-desconocida}); no hay cross-compile"
    fi
    die "--native sólo aplica al host (${host_platform:-arquitectura desconocida}); ${single_platform} requiere Docker/QEMU o compilar nativo en esa arquitectura"
  fi
  mode="docker"
fi

if [[ "$mode" == "native" ]]; then
  info "modo: nativo (${host_arch}, sin Docker)"
else
  info "modo: Docker (buildx)"
  command -v docker >/dev/null 2>&1 ||
    die "docker no está disponible (usá --native si la plataforma es la del host)"
fi

# Los paquetes previos no cuentan como "nuevos": se registran antes del build.
declare -A debs_before=()
if [[ -d "$DIST_DIR" ]]; then
  while IFS= read -r -d '' deb_path; do
    debs_before["$deb_path"]=1
  done < <(find "$DIST_DIR" -type f -name '*.deb' -print0 2>/dev/null)
fi
build_started="$(date +%s)"

info "compilando .deb ${VERSION:-<versión autogenerada>} para ${platforms_csv} ..."
if [[ "$mode" == "native" ]]; then
  if ! ( build_native "$host_arch" ); then
    printf '✗ build nativo falló\n' >&2
    printf 'status=error\n'
    exit 1
  fi
else
  if ! (cd "$REPO_ROOT" && PLATFORMS="$platforms_csv" VERSION="${VERSION:-}" ./scripts/buildx.sh); then
    printf '✗ buildx.sh falló\n' >&2
    printf 'status=error\n'
    exit 1
  fi
fi

mapfile -t entries < <(deb_entries)
new_count=0
printf '→ .deb en dist/ (más nuevos al final):\n'
if (( ${#entries[@]} == 0 )); then
  printf '  (ninguno)\n'
fi
for entry in "${entries[@]}"; do
  mtime="${entry%%$'\t'*}"
  deb_path="${entry#*$'\t'}"
  rel_path="${deb_path#"${REPO_ROOT}/"}"
  size="$(du -h -- "$deb_path" 2>/dev/null | cut -f1 || true)"
  is_new=0
  if [[ -z "${debs_before[$deb_path]:-}" ]]; then
    is_new=1
  fi
  if [[ "$mtime" =~ ^[0-9]+$ ]] && (( mtime >= build_started - 1 )); then
    is_new=1
  fi
  if (( is_new )); then
    new_count=$((new_count + 1))
    printf '  ✓ %6s  %s\n' "${size:-?}" "$rel_path"
  else
    printf '    %6s  %s\n' "${size:-?}" "$rel_path"
  fi
done

if (( new_count > 0 )); then
  printf '✓ %d .deb nuevo(s) en dist/\n' "$new_count"
  printf 'status=built platforms=%s\n' "$platforms_csv"
  exit 0
fi

printf '✗ no se generó ningún .deb nuevo en %s\n' "$DIST_DIR" >&2
printf 'status=error\n'
exit 1
