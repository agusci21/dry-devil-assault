#!/usr/bin/env bash
#
# Verifica que la cobertura de lib/ sea 100 %.
# Uso: ./scripts/check_coverage.sh [coverage/lcov.info]
#
set -euo pipefail

COVERAGE_FILE="${1:-coverage/lcov.info}"

if [[ ! -f "$COVERAGE_FILE" ]]; then
  echo "No se encontró '$COVERAGE_FILE'." >&2
  echo "Ejecuta primero: flutter test --coverage" >&2
  exit 1
fi

python3 - "$COVERAGE_FILE" <<'PY'
import sys

path = sys.argv[1]
lf: dict[str, int] = {}
lh: dict[str, int] = {}
current = None

with open(path) as f:
    for line in f:
        line = line.strip()
        if line.startswith("SF:"):
            current = line[3:]
            lf[current] = 0
            lh[current] = 0
        elif line.startswith("LF:"):
            lf[current] = int(line[3:])
        elif line.startswith("LH:"):
            lh[current] = int(line[3:])

total_lf = 0
total_lh = 0
below = []
for file in sorted(lf):
    if not file.startswith("lib/"):
        continue
    found = lf[file]
    hit = lh[file]
    total_lf += found
    total_lh += hit
    if found > 0 and hit < found:
        below.append((file, found, hit))

pct = 100.0 * total_lh / total_lf if total_lf else 100.0
print(f"Cobertura de lib/: {total_lh}/{total_lf} = {pct:.2f}%")

for file, found, hit in below:
    print(f"  INCOMPLETO {file}: {hit}/{found}")

if below or (total_lf > 0 and total_lh < total_lf):
    print("COBERTURA INSUFICIENTE: se requiere 100%.")
    sys.exit(1)

print("Cobertura 100% OK.")
PY
