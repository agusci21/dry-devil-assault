#!/usr/bin/env bash
#
# Gate final: analyze limpio + suite completa + cobertura 100 % de lib/.
# Salida filtrada para no inflar el contexto del agente.
#
# Uso: ./scripts/check_full.sh
#
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/.."

if ! command -v flutter >/dev/null 2>&1; then
  echo "flutter no está en PATH." >&2
  exit 1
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

echo "== tests + cobertura =="
if ! flutter test --coverage --no-pub --reporter compact >"$log" 2>&1; then
  tr '\r' '\n' <"$log" | grep -E '\[E\]|Expected:|Actual:|Which:|Some tests failed|Error:|error:' | sed 's/[[:space:]]*$//' | head -60 || true
  tr '\r' '\n' <"$log" | grep -vE '^[0-9]{2}:[0-9]{2} \+' | sed 's/[[:space:]]*$//' | tail -40 || true
  echo "TESTS FAIL"
  exit 1
fi
tr '\r' '\n' <"$log" | grep -E 'All tests passed!' | sed 's/[[:space:]]*$//' | tail -1 || true
echo "tests OK"

echo "== gate de cobertura =="
./scripts/check_coverage.sh
