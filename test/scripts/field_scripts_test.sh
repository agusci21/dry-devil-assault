#!/bin/sh
# SPDX-License-Identifier: AGPL-3.0-or-later
#
# Smoke test de los scripts de campo de Dry Devil.
#
# Uso (desde la raíz del repo, como usuario normal; no necesita root):
#   sh ./test/scripts/field_scripts_test.sh
#   ./test/scripts/field_scripts_test.sh   (si el archivo es ejecutable)
#
# No usa el systemd/bluetooth reales: crea stubs de systemctl, bluetoothctl,
# sdptool, systemd-run y sync en un PATH temporal, copia los scripts de
# packaging/usr/local/sbin a un SBIN temporal y apunta los directorios de
# estado a $TMP. No cubre cobertura Dart; valida contratos JSON e idempotencia.

set -eu

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
SRC="$ROOT/packaging/usr/local/sbin"
TMP="$(mktemp -d "${TMPDIR:-/tmp}/dry-devil-field.XXXXXX")"
trap 'rm -rf "$TMP"' EXIT HUP INT TERM

BIN="$TMP/bin"
SBIN="$TMP/sbin"
RUN="$TMP/run"
BT_STATE="$TMP/bt-state"
mkdir -p "$BIN" "$SBIN" "$RUN" "$BT_STATE"

cp "$SRC"/dry-devil-* "$SBIN"/
chmod +x "$SBIN"/*

# Agente falso: no requiere D-Bus y permanece vivo hasta que pairing lo mate.
cat >"$SBIN/dry-devil-btagent" <<'EOF'
#!/bin/sh
echo "agent ready" >&2
exec sleep 300
EOF
chmod +x "$SBIN/dry-devil-btagent"

cat >"$BIN/systemctl" <<'EOF'
#!/bin/sh
cmd="${1:-}"
shift || true
case "$cmd" in
  show)
    echo "LoadState=loaded"
    echo "ActiveState=active"
    echo "UnitFileState=enabled"
    ;;
  is-enabled)
    echo "enabled"
    ;;
  is-active)
    echo "active"
    ;;
  enable|disable|start|stop|restart|daemon-reload|daemon-reexec|isolate|set-default|poweroff|reboot)
    :
    ;;
  *)
    :
    ;;
esac
exit 0
EOF

cat >"$BIN/bluetoothctl" <<'EOF'
#!/bin/sh
cmd="${1:-}"
shift || true
case "$cmd" in
  power)
    if [ "${1:-}" = on ]; then : >"$STUB_BT_STATE/powered"; else rm -f "$STUB_BT_STATE/powered"; fi
    ;;
  pairable)
    if [ "${1:-}" = on ]; then : >"$STUB_BT_STATE/pairable"; else rm -f "$STUB_BT_STATE/pairable"; fi
    ;;
  discoverable)
    if [ "${1:-}" = on ]; then : >"$STUB_BT_STATE/discoverable"; else rm -f "$STUB_BT_STATE/discoverable"; fi
    ;;
  show)
    echo "Controller 00:11:22:33:44:55 (public)"
    if [ -f "$STUB_BT_STATE/powered" ]; then echo "	Powered: yes"; else echo "	Powered: no"; fi
    if [ -f "$STUB_BT_STATE/pairable" ]; then echo "	Pairable: yes"; else echo "	Pairable: no"; fi
    if [ -f "$STUB_BT_STATE/discoverable" ]; then echo "	Discoverable: yes"; else echo "	Discoverable: no"; fi
    ;;
esac
exit 0
EOF

for stub in sdptool systemd-run sync; do
  cat >"$BIN/$stub" <<'EOF'
#!/bin/sh
exit 0
EOF
done
chmod +x "$BIN"/*

export PATH="$BIN:$PATH"
export STUB_BT_STATE="$BT_STATE"
export DRY_DEVIL_SBIN="$SBIN"
export DRY_DEVIL_RUN_DIR="$RUN"
export DRY_DEVIL_KIOSK_MARKER="$TMP/kiosk"
export DRY_DEVIL_FIELD_STATE="$TMP/field-configured"
export DRY_DEVIL_DEFAULTS="$TMP/default-dry-devil"
export DRY_DEVIL_BTAGENT="$SBIN/dry-devil-btagent"
export DRY_DEVIL_PROVISION="$TMP/no-provision"

FAILS=0
ok() { printf 'ok  %s\n' "$*"; }
bad() {
  printf 'FAIL %s\n' "$*" >&2
  FAILS=$((FAILS + 1))
}

check_json() {
  label="$1"
  json="$2"
  if printf '%s' "$json" | python3 -c 'import json, sys; json.load(sys.stdin)' 2>/dev/null; then
    ok "$label: JSON"
  else
    bad "$label: JSON inválido -> $json"
  fi
}

status_json() {
  script="$1"
  "$SBIN/dry-devil-$script" status --json 2>/dev/null || true
}

# 1. status --json parseable de cada función.
for script in bluetooth terminal control kiosk pairing data-port; do
  check_json "$script status" "$(status_json "$script")"
done

# 1b. data-port: status y cambio gadget/host sobre /boot simulado.
DP="$TMP/data-port"
mkdir -p "$DP/boot" "$DP/udc/fake" "$DP/dt/soc/usb@7e980000"
printf 'Raspberry Pi Zero 2 W Rev 1.0\0' > "$DP/model"
printf 'dtoverlay=dwc2,dr_mode=peripheral\n' > "$DP/boot/config.txt"
printf 'console=tty1 rootwait modules-load=dwc2,g_ether g_ether.dev_addr=02:dd:dd:dd:dd:01 g_ether.host_addr=02:dd:dd:dd:dd:02\n' > "$DP/boot/cmdline.txt"
printf 'peripheral\0' > "$DP/dt/soc/usb@7e980000/dr_mode"
dp_env="DRY_DEVIL_BOOT_DIR=$DP/boot DRY_DEVIL_MODEL_FILE=$DP/model DRY_DEVIL_UDC_DIR=$DP/udc DRY_DEVIL_DT_DIR=$DP/dt/soc"
check_json "data-port status" "$(env $dp_env "$SBIN/dry-devil-data-port" status --json)"
check_json "data-port host" "$(env $dp_env "$SBIN/dry-devil-data-port" host --json)"
grep -q '^dtoverlay=dwc2,dr_mode=host$' "$DP/boot/config.txt" && ok "data-port host: config" || bad "data-port host: config"
grep -q 'modules-load=dwc2,g_ether' "$DP/boot/cmdline.txt" && bad "data-port host: g_ether quedó" || ok "data-port host: sin g_ether"
check_json "data-port gadget" "$(env $dp_env "$SBIN/dry-devil-data-port" gadget --json)"
grep -q '^dtoverlay=dwc2,dr_mode=peripheral$' "$DP/boot/config.txt" && ok "data-port gadget: config" || bad "data-port gadget: config"
grep -q 'modules-load=dwc2,g_ether' "$DP/boot/cmdline.txt" && ok "data-port gadget: g_ether" || bad "data-port gadget: g_ether"
# En modo host dwc2 puede no registrar UDC: el equipo debe seguir soportado
# para poder volver a gadget.
mkdir -p "$DP/udc-empty"
if env $dp_env DRY_DEVIL_UDC_DIR="$DP/udc-empty" \
  "$SBIN/dry-devil-data-port" status --json | grep -q '"supported":true'; then
  ok "data-port host sin UDC: supported"
else
  bad "data-port host sin UDC: supported"
fi

# 2. on/off idempotentes (dos veces cada uno).
for script in bluetooth terminal control; do
  if "$SBIN/dry-devil-$script" on >/dev/null 2>&1 &&
    "$SBIN/dry-devil-$script" on >/dev/null 2>&1 &&
    "$SBIN/dry-devil-$script" off >/dev/null 2>&1 &&
    "$SBIN/dry-devil-$script" off >/dev/null 2>&1; then
    ok "$script on/off idempotente"
  else
    bad "$script on/off idempotente"
  fi
done

# 3. pairing: on crea deadline y agente; off los borra; ambos idempotentes.
if "$SBIN/dry-devil-pairing" on --seconds=60 >/dev/null 2>&1 &&
  "$SBIN/dry-devil-pairing" on --seconds=60 >/dev/null 2>&1; then
  ok "pairing on idempotente"
else
  bad "pairing on idempotente"
fi
if [ -f "$RUN/pairing.deadline" ]; then
  ok "pairing on crea deadline"
else
  bad "pairing on crea deadline"
fi
if [ -f "$RUN/btdiscover.pid" ]; then
  ok "pairing on crea pid del agente"
else
  bad "pairing on crea pid del agente"
fi
if "$SBIN/dry-devil-pairing" off >/dev/null 2>&1 &&
  "$SBIN/dry-devil-pairing" off >/dev/null 2>&1; then
  ok "pairing off idempotente"
else
  bad "pairing off idempotente"
fi
if [ ! -e "$RUN/pairing.deadline" ] && [ ! -e "$RUN/btdiscover.pid" ]; then
  ok "pairing off borra deadline y pid"
else
  bad "pairing off borra deadline y pid"
fi

# 4. firstboot: fuera de Pi (override) y con autoprovisión desactivada no toca
#    el marcador ni ejecuta servicios.
rm -f "$TMP/field-configured"
if DRY_DEVIL_FORCE_PI=0 DRY_DEVIL_AUTOPROVISION=1 \
  "$SBIN/dry-devil-field" firstboot >/dev/null 2>&1; then
  if [ ! -e "$TMP/field-configured" ]; then
    ok "firstboot fuera de Pi no configura"
  else
    bad "firstboot fuera de Pi creó el marcador"
  fi
else
  bad "firstboot fuera de Pi devolvió error"
fi

if DRY_DEVIL_FORCE_PI=1 DRY_DEVIL_AUTOPROVISION=0 \
  "$SBIN/dry-devil-field" firstboot >/dev/null 2>&1; then
  if [ ! -e "$TMP/field-configured" ]; then
    ok "firstboot con AUTOPROVISION=0 no configura"
  else
    bad "firstboot con AUTOPROVISION=0 creó el marcador"
  fi
else
  bad "firstboot con AUTOPROVISION=0 devolvió error"
fi

# 5. firstboot positivo en Pi simulada: prepara servicios, abre pareo y deja
#    el marcador 0600.
if DRY_DEVIL_FORCE_PI=1 DRY_DEVIL_AUTOPROVISION=1 DRY_DEVIL_PAIRING_SECONDS=60 \
  "$SBIN/dry-devil-field" firstboot >/dev/null 2>&1; then
  ok "firstboot en Pi simulada"
else
  bad "firstboot en Pi simulada"
fi
if [ -f "$TMP/field-configured" ]; then
  ok "firstboot crea marcador"
  mode="$(stat -c %a "$TMP/field-configured" 2>/dev/null || echo '?')"
  if [ "$mode" = "600" ]; then
    ok "marcador firstboot 0600"
  else
    bad "marcador firstboot con modo $mode (esperado 600)"
  fi
else
  bad "firstboot no crea marcador"
fi
"$SBIN/dry-devil-pairing" off >/dev/null 2>&1 || true

# 6. status agregado de field también es JSON válido.
check_json "field status" "$("$SBIN/dry-devil-field" status --json 2>/dev/null || true)"

# 7. token de la API: se imprime sin secretos de más y falla sin provisionador.
PROVISION="$TMP/provision"
cat >"$PROVISION" <<'EOF'
#!/bin/sh
case "${1:-}" in
  --print-token) echo "token-de-prueba" ;;
esac
exit 0
EOF
chmod +x "$PROVISION"
TOKEN_OUT="$(DRY_DEVIL_PROVISION="$PROVISION" DRY_DEVIL_DATA_DIR="$TMP/data" \
  "$SBIN/dry-devil-field" token 2>/dev/null || true)"
if [ "$TOKEN_OUT" = "token-de-prueba" ]; then
  ok "field token imprime el token"
else
  bad "field token devolvió '$TOKEN_OUT'"
fi
if DRY_DEVIL_PROVISION="$TMP/no-provision" \
  "$SBIN/dry-devil-field" token >/dev/null 2>&1; then
  bad "field token sin provisionador debió fallar"
else
  ok "field token falla sin provisionador"
fi

if [ "$FAILS" -ne 0 ]; then
  printf '\n%d fallo(s)\n' "$FAILS" >&2
  exit 1
fi
printf '\nOK: smoke test de scripts de campo\n'
