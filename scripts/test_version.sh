#!/usr/bin/env bash
#
# Tests de scripts/lib/version.sh.
# Autónomo: no usa red, Docker, SSH ni Flutter. Se puede ejecutar desde
# cualquier directorio.
#
# Uso:
#   ./scripts/test_version.sh
#
set -uo pipefail

script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"

# El test debe funcionar desde cualquier cwd; a partir de aquí todo es absoluto.
cd / || exit 1

# shellcheck source=lib/version.sh
# shellcheck disable=SC1091
source "${script_dir}/lib/version.sh"

fixture="$(mktemp -d)"
copy_root="$(mktemp -d)"
trap 'rm -rf "$fixture" "$copy_root"' EXIT

pass=0
fail=0

ok() {
  printf 'ok   %s\n' "$1"
  pass=$((pass + 1))
}

ko() {
  printf 'FAIL %s\n' "$1" >&2
  fail=$((fail + 1))
}

check_eq() {
  local name="$1" expected="$2" actual="$3"
  if [[ "$actual" == "$expected" ]]; then
    ok "$name"
  else
    ko "$name (esperado '$expected', obtenido '$actual')"
  fi
}

check_ne() {
  local name="$1" unexpected="$2" actual="$3"
  if [[ "$actual" != "$unexpected" ]]; then
    ok "$name"
  else
    ko "$name (no cambió: '$actual')"
  fi
}

check_match() {
  local name="$1" regex="$2" actual="$3"
  if [[ "$actual" =~ $regex ]]; then
    ok "$name"
  else
    ko "$name ('$actual' no casa con $regex)"
  fi
}

check_empty() {
  local name="$1" actual="$2"
  if [[ -z "$actual" ]]; then
    ok "$name"
  else
    ko "$name (se esperaba vacío, obtenido '$actual')"
  fi
}

# --- Fixture ---------------------------------------------------------------

mkdir -p "${fixture}/lib/sub"
printf 'name: dry_devil\nversion: 0.1.2+1\n' >"${fixture}/pubspec.yaml"
printf '# lock de prueba\n' >"${fixture}/pubspec.lock"
printf 'void main() {}\n' >"${fixture}/lib/main.dart"
printf 'class X {}\n' >"${fixture}/lib/sub/x.dart"
printf '// nombre con espacios\n' >"${fixture}/lib/con espacio.dart"

# --- dd_repo_root / dd_base_version ---------------------------------------

check_eq "dd_repo_root" "$(cd "${script_dir}/.." && pwd)" "$(dd_repo_root)"
check_eq "dd_base_version" "0.1.2" "$(dd_base_version "$fixture")"

# pubspec admite comillas alrededor de la versión; Debian no.
mkdir -p "${fixture}/quoted"
printf "version: '0.3.0+4'\n" >"${fixture}/quoted/pubspec.yaml"
check_eq "dd_base_version admite comillas" "0.3.0" "$(dd_base_version "${fixture}/quoted")"

# --- dd_source_hash --------------------------------------------------------

hash1="$(dd_source_hash "$fixture")"
check_match "dd_source_hash son 12 hex" '^[0-9a-f]{12}$' "$hash1"

hash2="$(dd_source_hash "$fixture")"
check_eq "dd_source_hash es determinista" "$hash1" "$hash2"

cp -a "${fixture}/." "${copy_root}/"
check_eq "dd_source_hash ignora la ruta absoluta" "$hash1" "$(dd_source_hash "$copy_root")"

touch -d '2001-01-01 00:00:00 UTC' \
  "${fixture}/lib/main.dart" \
  "${fixture}/lib/sub/x.dart" \
  "${fixture}/lib/con espacio.dart" \
  "${fixture}/pubspec.yaml" \
  "${fixture}/pubspec.lock"
check_eq "dd_source_hash ignora mtime" "$hash1" "$(dd_source_hash "$fixture")"

prev="$hash1"

printf '// cambio\n' >>"${fixture}/lib/main.dart"
cur="$(dd_source_hash "$fixture")"
check_ne "dd_source_hash cambia con el contenido de lib/" "$prev" "$cur"
prev="$cur"

mv "${fixture}/lib/sub/x.dart" "${fixture}/lib/sub/y.dart"
cur="$(dd_source_hash "$fixture")"
check_ne "dd_source_hash cambia al renombrar" "$prev" "$cur"
prev="$cur"

printf '# lock 2\n' >"${fixture}/pubspec.lock"
cur="$(dd_source_hash "$fixture")"
check_ne "dd_source_hash cambia con pubspec.lock" "$prev" "$cur"
prev="$cur"

printf 'description: cambio\n' >>"${fixture}/pubspec.yaml"
cur="$(dd_source_hash "$fixture")"
check_ne "dd_source_hash cambia con pubspec.yaml" "$prev" "$cur"
prev="$cur"

mkdir -p "${fixture}/docs" "${fixture}/test"
printf 'nota\n' >"${fixture}/docs/foo.md"
printf 'void main() {}\n' >"${fixture}/test/foo_test.dart"
check_eq "dd_source_hash ignora docs/ y test/" "$prev" "$(dd_source_hash "$fixture")"

mkdir -p "${fixture}/sin_lib"
if dd_source_hash "${fixture}/sin_lib" >/dev/null 2>&1; then
  ko "dd_source_hash falla sin lib/"
else
  ok "dd_source_hash falla sin lib/"
fi

# --- dd_package_version ----------------------------------------------------

check_match "dd_package_version formato" \
  '^0\.1\.2[+][0-9]{8}T[0-9]{6}Z[.]g[0-9a-f]{12}$' \
  "$(dd_package_version "$fixture")"

# --- dd_hash_from_version / dd_hash_from_deb_name -------------------------

check_eq "dd_hash_from_version extrae el hash" \
  "abcdef123456" \
  "$(dd_hash_from_version '0.1.2+20260101T000000Z.gabcdef123456')"
check_empty "dd_hash_from_version sin hash (1.0.0)" \
  "$(dd_hash_from_version '1.0.0')"
check_empty "dd_hash_from_version sin hash (1.0.0+1)" \
  "$(dd_hash_from_version '1.0.0+1')"
if dd_hash_from_version '1.0.0' >/dev/null; then
  ok "dd_hash_from_version devuelve 0 sin hash"
else
  ko "dd_hash_from_version devuelve 0 sin hash"
fi

check_eq "dd_hash_from_deb_name extrae el hash" \
  "abcdef123456" \
  "$(dd_hash_from_deb_name 'dry_devil_0.1.2+20260101T000000Z.gabcdef123456_arm64.deb')"
check_empty "dd_hash_from_deb_name sin hash" \
  "$(dd_hash_from_deb_name 'dry_devil_1.0.0_arm64.deb')"

# --- dd_latest_deb ---------------------------------------------------------

debs="${fixture}/debs"
mkdir -p "${debs}/sub" "${fixture}/sin_debs"
old_deb="${debs}/dry_devil_0.1.2+20260101T000000Z.g111111111111_arm64.deb"
new_deb="${debs}/sub/dry_devil_0.1.2+20260102T000000Z.g222222222222_arm64.deb"
other_arch="${debs}/dry_devil_0.1.2+20260103T000000Z.g333333333333_amd64.deb"
: >"$old_deb"
: >"$new_deb"
: >"$other_arch"
: >"${debs}/no-es-un-deb.txt"
touch -d '2026-01-01 00:00:00 UTC' "$old_deb"
touch -d '2026-01-02 00:00:00 UTC' "$new_deb"
touch -d '2026-01-03 00:00:00 UTC' "$other_arch"

check_eq "dd_latest_deb devuelve el más reciente" \
  "$new_deb" "$(dd_latest_deb "$debs" arm64)"

if dd_latest_deb "${fixture}/sin_debs" arm64 >/dev/null 2>&1; then
  ko "dd_latest_deb falla sin .deb"
else
  ok "dd_latest_deb falla sin .deb"
fi

# --- Resumen ---------------------------------------------------------------

printf '\n%d ok, %d fallos\n' "$pass" "$fail"
if ((fail > 0)); then
  exit 1
fi
exit 0
