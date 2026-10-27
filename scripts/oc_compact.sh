#!/usr/bin/env bash
#
# Compacta la sesión actual de OpenCode si el contexto supera el umbral.
# El ID de sesión figura en el system prompt de la conversación.
#
# Uso:
#   ./scripts/oc_compact.sh <session-id>            # umbral 150k
#   ./scripts/oc_compact.sh <session-id> 0          # compactar siempre
#   ./scripts/oc_compact.sh <session-id> 250000     # umbral custom
#
set -euo pipefail

if (($# < 1)); then
  echo "Uso: $0 <session-id> [umbral_tokens]" >&2
  exit 2
fi

SID="$1"
THRESHOLD="${2:-150000}"

ctx="$(
  python3 - "$SID" <<'PY'
import json
import os
import sqlite3
import sys

sid = sys.argv[1]
data_home = os.environ.get("XDG_DATA_HOME") or os.path.expanduser("~/.local/share")
db = os.path.join(data_home, "opencode", "opencode.db")

if not os.path.exists(db):
    print(0)
    raise SystemExit(0)

try:
    con = sqlite3.connect(f"file:{db}?mode=ro", uri=True, timeout=2)
    rows = con.execute(
        "SELECT data FROM session_message "
        "WHERE session_id = ? AND type = 'assistant' "
        "ORDER BY seq DESC LIMIT 50",
        (sid,),
    ).fetchall()
except Exception:
    print(0)
    raise SystemExit(0)

for (raw,) in rows:
    try:
        data = json.loads(raw)
    except Exception:
        continue
    tokens = data.get("tokens")
    if not tokens:
        continue
    cache = tokens.get("cache") or {}
    print(int(tokens.get("input") or 0) + int(cache.get("read") or 0))
    break
else:
    print(0)
PY
)"

ctx="${ctx:-0}"

if ((ctx < THRESHOLD)); then
  printf 'Contexto ~%sk < %sk: no compacto.\n' "$((ctx / 1000))" "$((THRESHOLD / 1000))"
  exit 0
fi

OC_BIN="${OPENCODE_CLI:-}"
if [[ -z "$OC_BIN" ]]; then
  OC_BIN="$(command -v opencode-cli 2>/dev/null || true)"
fi
if [[ -z "$OC_BIN" ]]; then
  OC_BIN="$(command -v opencode 2>/dev/null || true)"
fi
if [[ -z "$OC_BIN" ]]; then
  OC_BIN="$(
    find "$HOME/.config/ai.opencode.desktop/cli" -maxdepth 3 -type f -name opencode-cli 2>/dev/null \
      | sort -V | tail -1 || true
  )"
fi

if [[ -z "$OC_BIN" ]]; then
  echo "No encontré opencode-cli. Compactá manualmente desde la app." >&2
  exit 1
fi

printf 'Contexto ~%sk >= %sk: compactando %s...\n' \
  "$((ctx / 1000))" "$((THRESHOLD / 1000))" "$SID"

"$OC_BIN" api post "/api/session/$SID/compact" --data '{}'
