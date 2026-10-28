#!/usr/bin/env bash
#
# Utilidades de versionado para los scripts de Dry Devil.
# Se puede sourcear sin efectos secundarios:
#
#   source scripts/lib/version.sh
#   dd_package_version
#
# Todas las funciones funcionan con `set -euo pipefail` en el llamador.

# Raíz del repositorio, deducida de la ubicación de este fichero
# (scripts/lib/version.sh -> dos niveles arriba). Funciona aunque el
# llamador esté en otro directorio.
dd_repo_root() {
  local lib_dir root
  lib_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
  root="$(cd -- "${lib_dir}/../.." && pwd)"
  printf '%s\n' "$root"
}

# Versión base del pubspec, sin build number: 0.1.2+1 -> 0.1.2.
dd_base_version() {
  local root="${1:-$(dd_repo_root)}"
  local pubspec version

  pubspec="${root}/pubspec.yaml"
  if [[ ! -f "$pubspec" ]]; then
    printf 'version.sh: no existe %s\n' "$pubspec" >&2
    return 1
  fi

  version="$(sed -n 's/^version:[[:space:]]*//p' "$pubspec")"
  version="${version%%$'\n'*}" # primera coincidencia
  version="${version%%#*}"     # quitar comentario
  version="${version//[[:space:]]/}"
  # pubspec admite la versión entre comillas; Debian no.
  version="${version%\"}"
  version="${version#\"}"
  version="${version%\'}"
  version="${version#\'}"
  version="${version%%+*}"     # quitar build number

  if [[ -z "$version" ]]; then
    printf "version.sh: no se encontró 'version:' en %s\n" "$pubspec" >&2
    return 1
  fi

  printf '%s\n' "$version"
}

# Hash determinista del contenido de la app: lib/ + pubspec.yaml + pubspec.lock.
# No depende de mtime ni de la ruta absoluta y soporta nombres con espacios.
dd_source_hash() {
  local root="${1:-$(dd_repo_root)}"

  if [[ ! -d "${root}/lib" ]]; then
    printf 'version.sh: no existe el directorio %s/lib\n' "$root" >&2
    return 1
  fi
  if [[ ! -f "${root}/pubspec.yaml" ]]; then
    printf 'version.sh: no existe %s/pubspec.yaml\n' "$root" >&2
    return 1
  fi
  if [[ ! -f "${root}/pubspec.lock" ]]; then
    printf 'version.sh: no existe %s/pubspec.lock\n' "$root" >&2
    return 1
  fi

  (
    cd -- "$root" || exit 1
    {
      find lib -type f -print0
      printf '%s\0' pubspec.yaml pubspec.lock
    } | LC_ALL=C sort -z | while IFS= read -r -d '' rel; do
      # sha256sum ya incluye la ruta relativa en su salida.
      sha256sum -- "$rel" || exit 1
    done | sha256sum | cut -c1-12
  )
}

# Timestamp UTC del momento de la llamada (no se cachea en variables).
dd_stamp() {
  date -u +%Y%m%dT%H%M%SZ
}

# Versión de paquete completa: <base>+<stamp>.g<hash12>.
dd_package_version() {
  local root="${1:-$(dd_repo_root)}"
  local base hash

  base="$(dd_base_version "$root")" || return 1
  hash="$(dd_source_hash "$root")" || return 1
  printf '%s+%s.g%s\n' "$base" "$(dd_stamp)" "$hash"
}

# Hash embebido en una versión (…+.g<12 hex>). Vacío si no lo lleva.
dd_hash_from_version() {
  local version="${1:-}"

  if [[ "$version" =~ \.g([0-9a-f]{12})$ ]]; then
    printf '%s\n' "${BASH_REMATCH[1]}"
  fi
  return 0
}

# Igual que dd_hash_from_version, pero desde un nombre dry_devil_<ver>_<arch>.deb.
dd_hash_from_deb_name() {
  local name="${1:-}"
  local base version

  base="${name##*/}"
  if [[ "$base" =~ ^dry_devil_(.+)_[^_]+\.deb$ ]]; then
    version="${BASH_REMATCH[1]}"
    dd_hash_from_version "$version"
  fi
  return 0
}

# .deb más reciente para una arquitectura, buscando recursivamente en <dir>.
dd_latest_deb() {
  local dir="${1:-}" arch="${2:-}"
  local listing first best

  if [[ -z "$dir" || -z "$arch" ]]; then
    printf 'version.sh: uso: dd_latest_deb <dir> <arch>\n' >&2
    return 1
  fi
  if [[ ! -d "$dir" ]]; then
    printf 'version.sh: no existe el directorio %s\n' "$dir" >&2
    return 1
  fi

  # Mismo criterio que el find -printf '%T@ %p' | sort -nr | head -n1, pero
  # sin head para no provocar SIGPIPE con pipefail.
  listing="$(find "$dir" -type f -name "dry_devil_*_${arch}.deb" -printf '%T@\t%p\n' |
    LC_ALL=C sort -nr)"
  first="${listing%%$'\n'*}"
  best="${first#*$'\t'}"
  if [[ -z "$best" || "$best" == "$first" ]]; then
    return 1
  fi

  printf '%s\n' "$best"
}
