#!/usr/bin/env bash
#
# Compila el .deb de Dry Devil para una o ambas arquitecturas objetivo.
#
# Uso:
#   ./scripts/build-deb-package.sh
#   ./scripts/build-deb-package.sh --platforms linux/arm64
#   ./scripts/build-deb-package.sh --platforms=linux/amd64,linux/arm64 --version 1.2.3
#   PLATFORMS=linux/arm64 VERSION=1.2.3 ./scripts/build-deb-package.sh
#
# Opciones:
#   -h, --help           muestra esta ayuda y sale
#   --platforms <csv>    plataformas Buildx separadas por coma; sólo se
#                        aceptan linux/amd64 y linux/arm64
#   --version <v>        versión del paquete; si se omite, buildx.sh autogenera
#                        `<base pubspec>+<UTC stamp>.g<hash12>`
#
# Variables:
#   PLATFORMS  igual que --platforms (la opción manda si se pasan ambas).
#              Sólo linux/amd64 y linux/arm64; cualquier otra cosa es error.
#   VERSION    igual que --version.
#
# Interactivo (TTY):
#   Si no se definió PLATFORMS ni --platforms, se muestra un menú de selección
#   múltiple con las dos arquitecturas marcadas por defecto. Espacio alterna,
#   Enter confirma y q/ESC cancela. Cancelar no compila y sale con 3 (Ctrl-C:
#   130).
#   Si PLATFORMS/--platforms está definido, no se pregunta: se usa tal cual.
#
# Sin TTY:
#   No se muestra el menú. Se usa PLATFORMS si está definida; si no, el default
#   linux/amd64,linux/arm64 (ambas plataformas), avisando por stderr con
#   `⚠ sin TTY: ...`.
#
# Ejemplos:
#   # Menú interactivo (TTY) y compilación de lo elegido.
#   ./scripts/build-deb-package.sh
#
#   # Sólo Raspberry Pi, versión fijada a mano.
#   ./scripts/build-deb-package.sh --platforms linux/arm64 --version 0.1.2
#
#   # CI sin TTY: ambas plataformas con el default.
#   ./scripts/build-deb-package.sh </dev/null
#
#   # Fuerza una plataforma por entorno (sin menú).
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

DIST_DIR="${REPO_ROOT}/dist"
PLATFORMS="${PLATFORMS:-}"
VERSION="${VERSION:-}"
platforms_csv=""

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

command -v docker >/dev/null 2>&1 || die "docker no está disponible"

# Los paquetes previos no cuentan como "nuevos": se registran antes del build.
declare -A debs_before=()
if [[ -d "$DIST_DIR" ]]; then
  while IFS= read -r -d '' deb_path; do
    debs_before["$deb_path"]=1
  done < <(find "$DIST_DIR" -type f -name '*.deb' -print0 2>/dev/null)
fi
build_started="$(date +%s)"

info "compilando .deb ${VERSION:-<versión autogenerada>} para ${platforms_csv} ..."
if ! (cd "$REPO_ROOT" && PLATFORMS="$platforms_csv" VERSION="${VERSION:-}" ./scripts/buildx.sh); then
  printf '✗ buildx.sh falló\n' >&2
  printf 'status=error\n'
  exit 1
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
