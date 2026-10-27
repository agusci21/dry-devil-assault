#!/usr/bin/env bash
#
# Chequeo rápido: analyze + tests dirigidos, con salida filtrada.
# Pensado para el ciclo de desarrollo. El gate final es check_full.sh.
#
# Uso:
#   ./scripts/check_fast.sh                          # detecta tests por git diff
#   ./scripts/check_fast.sh test/modules/nmap        # rutas explícitas
#   ./scripts/check_fast.sh test/core/result_test.dart
#
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/.."

if ! command -v flutter >/dev/null 2>&1; then
  echo "flutter no está en PATH." >&2
  exit 1
fi

targets=("$@")

if ((${#targets[@]} == 0)); then
  mapfile -t changed < <(
    git diff --name-only --diff-filter=ACMR HEAD -- '*.dart' 2>/dev/null || true
    git ls-files --others --exclude-standard -- '*.dart' 2>/dev/null || true
  )

  for f in "${changed[@]}"; do
    if [[ "$f" == test/* ]]; then
      targets+=("$f")
    elif [[ "$f" == lib/modules/* ]]; then
      feature="${f#lib/modules/}"
      feature="${feature%%/*}"
      [[ -d "test/modules/$feature" ]] && targets+=("test/modules/$feature")
    elif [[ "$f" == lib/* ]]; then
      area="${f#lib/}"
      area="${area%%/*}"
      [[ -d "test/$area" ]] && targets+=("test/$area")
    fi
  done

  if ((${#targets[@]})); then
    mapfile -t targets < <(printf '%s\n' "${targets[@]}" | sort -u)
  fi
fi

log="$(mktemp)"
trap 'rm -f "$log"' EXIT

echo "== analyze =="
if ! flutter analyze --no-pub >"$log" 2>&1; then
  grep -E '^\s*(error|warning|info)' "$log" | head -40 || true
  tail -20 "$log"
  echo "ANALYZE FAIL"
  exit 1
fi
echo "analyze OK"

if ((${#targets[@]} == 0)); then
  echo "Sin tests dirigidos detectados. Pasá rutas explícitas para correr tests."
  exit 0
fi

echo "== tests dirigidos: ${targets[*]} =="
if ! flutter test --no-pub --reporter compact "${targets[@]}" >"$log" 2>&1; then
  tr '\r' '\n' <"$log" | grep -E '\[E\]|Expected:|Actual:|Which:|Some tests failed|Error:|error:' | sed 's/[[:space:]]*$//' | head -60 || true
  tr '\r' '\n' <"$log" | grep -vE '^[0-9]{2}:[0-9]{2} \+' | sed 's/[[:space:]]*$//' | tail -40 || true
  echo "TESTS FAIL"
  exit 1
fi

tr '\r' '\n' <"$log" | grep -E 'All tests passed!' | sed 's/[[:space:]]*$//' | tail -1 || true
echo "TESTS OK"
