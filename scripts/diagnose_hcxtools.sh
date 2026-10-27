#!/usr/bin/env bash
#
# Diagnóstico de captura WiFi con hcxtools en la Raspberry Pi.
#
# Ejecuta una batería de comprobaciones (entorno, herramientas, adaptador,
# monitor mode, inyección, rcascan con hcxdumptool y conversión a .22000) y
# guarda TODA la salida (stdout + stderr) en un único fichero de tu carpeta
# personal:
#
#   ~/hcxtools_diag_AAAAMMDD-HHMMSS.txt
#
# Las capturas se guardan junto al log, con el mismo nombre:
#   ~/hcxtools_diag_AAAAMMDD-HHMMSS.pcapng   (tráfico crudo)
#   ~/hcxtools_diag_AAAAMMDD-HHMMSS.22000    (hashes, solo si hay algo)
#
# Uso:
#   sudo ./scripts/diagnose_hcxtools.sh                 # autodetecta la interfaz
#   sudo ./scripts/diagnose_hcxtools.sh wlan1           # interfaz concreta
#   sudo ./scripts/diagnose_hcxtools.sh --iface wlan1 --seconds 30
#   sudo ./scripts/diagnose_hcxtools.sh wlan1 30        # 30 s de escaneo
#   sudo ./scripts/diagnose_hcxtools.sh --keep-network  # no parar NM/wpa_supplicant
#   ./scripts/diagnose_hcxtools.sh --help
#
# Variables de entorno:
#   DIAG_SECONDS   segundos de escaneo (20)
#   DIAG_KEEP_NET  1 = no tocar NetworkManager/wpa_supplicant (0)
#
# Necesita root (monitor mode + hcxdumptool). Si no lo eres, se re-ejecuta con
# sudo y el log se escribe igualmente en TU home (no en /root).
#
# AVISO: si estás conectado por SSH a través de la MISMA interfaz WiFi que vas a
# poner en monitor mode, la conexión se cortará. Usa Ethernet o consola serie.
#
# Uso autorizado únicamente: redes propias o con permiso explícito.
#
# El script NO aborta en el primer fallo: cada paso se registra con su código de
# salida y al final hay un RESUMEN con los puntos a depurar.
#
set -uo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd -- "${SCRIPT_DIR}/.." && pwd)"

IFACE=""
SECONDS_SCAN="${DIAG_SECONDS:-20}"
KEEP_NETWORK="${DIAG_KEEP_NET:-0}"

# ---------------------------------------------------------------------------
# Argumentos
# ---------------------------------------------------------------------------
usage() {
  awk 'NR > 1 && /^#/ { sub(/^# ?/, ""); print; next } NR > 1 { exit }' "${BASH_SOURCE[0]}"
  exit 0
}

while (($#)); do
  case "$1" in
    -h | --help) usage ;;
    --keep-network) KEEP_NETWORK=1 ;;
    --iface)
      shift
      IFACE="${1:-}"
      ;;
    --seconds)
      shift
      SECONDS_SCAN="${1:-$SECONDS_SCAN}"
      ;;
    --*) echo "Opción desconocida: $1" >&2; exit 2 ;;
    *)
      if [[ -z "$IFACE" ]]; then
        IFACE="$1"
      else
        SECONDS_SCAN="$1"
      fi
      ;;
  esac
  shift
done

if ! [[ "$SECONDS_SCAN" =~ ^[0-9]+$ ]] || ((SECONDS_SCAN < 5)); then
  echo "Segundos inválidos: '$SECONDS_SCAN' (mínimo 5)." >&2
  exit 2
fi
[[ "$KEEP_NETWORK" == "1" ]] || KEEP_NETWORK=0

# ---------------------------------------------------------------------------
# Root (re-ejecuta conservando los argumentos)
# ---------------------------------------------------------------------------
if ((EUID != 0)); then
  echo "Se necesita root para monitor mode y hcxdumptool; re-ejecutando con sudo..." >&2
  cmd=(env "DIAG_SECONDS=${SECONDS_SCAN}" "DIAG_KEEP_NET=${KEEP_NETWORK}" bash "${BASH_SOURCE[0]}")
  [[ -n "$IFACE" ]] && cmd+=(--iface "$IFACE")
  cmd+=(--seconds "$SECONDS_SCAN")
  exec sudo -- "${cmd[@]}"
fi

# Home real del usuario que invocó sudo (no /root).
TARGET_USER="${SUDO_USER:-$(id -un)}"
TARGET_HOME="$(getent passwd "$TARGET_USER" | cut -d: -f6)"
[[ -n "$TARGET_HOME" && -d "$TARGET_HOME" ]] || TARGET_HOME="$HOME"

STAMP="$(date +%Y%m%d-%H%M%S)"
LOG="${TARGET_HOME}/hcxtools_diag_${STAMP}.txt"
PCAP="${TARGET_HOME}/hcxtools_diag_${STAMP}.pcapng"
HS="${TARGET_HOME}/hcxtools_diag_${STAMP}.22000"

: >"$LOG"
exec 3>&1
exec > >(tee -a "$LOG") 2>&1

FAILS=()
WARNS=()

fail() { FAILS+=("$*"); printf '  [FALLO] %s\n' "$*"; }
warn() { WARNS+=("$*"); printf '  [AVISO] %s\n' "$*"; }
ok() { printf '  [ OK  ] %s\n' "$*"; }

sec() {
  printf '\n\n============================================================\n'
  printf '== %s\n' "$*"
  printf '============================================================\n'
}

# Ejecuta y registra, sin abortar nunca (devuelve el código real).
run() {
  printf '\n$ %s\n' "$*"
  local rc=0
  "$@" || rc=$?
  printf '[salida: %d]\n' "$rc"
  return "$rc"
}

# ---------------------------------------------------------------------------
# Restauración (se ejecuta siempre, también con Ctrl-C)
# ---------------------------------------------------------------------------
ORIG_TYPE=""
NM_WAS_ACTIVE=""
WPA_WAS_ACTIVE=""
RESTORED=0

cleanup() {
  ((RESTORED == 1)) && return 0
  RESTORED=1

  sec "9. RESTAURACIÓN"

  if [[ -n "$IFACE" ]]; then
    run ip link set "$IFACE" down
    run iw dev "$IFACE" set type "${ORIG_TYPE:-managed}"
    run ip link set "$IFACE" up
    run iw dev "$IFACE" info
  fi

  if ((KEEP_NETWORK == 0)); then
    [[ "$WPA_WAS_ACTIVE" == active ]] && run systemctl start wpa_supplicant
    [[ "$NM_WAS_ACTIVE" == active ]] && run systemctl start NetworkManager
  fi

  sec "RESUMEN"
  if ((${#FAILS[@]} == 0)); then
    ok "Sin fallos detectados."
  else
    printf 'Fallos (%d):\n' "${#FAILS[@]}"
    printf '  - %s\n' "${FAILS[@]}"
  fi
  if ((${#WARNS[@]})); then
    printf 'Avisos (%d):\n' "${#WARNS[@]}"
    printf '  - %s\n' "${WARNS[@]}"
  fi

  printf '\nLog completo:      %s\n' "$LOG"
  [[ -s "$PCAP" ]] && printf 'Captura cruda:     %s (%s)\n' "$PCAP" "$(du -h "$PCAP" | cut -f1)"
  [[ -s "$HS" ]] && printf 'Hashes .22000:     %s\n' "$HS"

  if [[ "$TARGET_USER" != "root" ]]; then
    chown "$TARGET_USER": "$LOG" 2>/dev/null || true
    [[ -e "$PCAP" ]] && chown "$TARGET_USER": "$PCAP" 2>/dev/null || true
    [[ -e "$HS" ]] && chown "$TARGET_USER": "$HS" 2>/dev/null || true
  fi

  printf 'Log: %s\n' "$LOG" >&3
  sync
}

trap cleanup EXIT
trap 'exit 130' INT TERM

# ---------------------------------------------------------------------------
sec "0. INVOCACIÓN"
printf 'Script:     %s\n' "${BASH_SOURCE[0]}"
printf 'Repo:       %s\n' "$REPO_ROOT"
printf 'Usuario:    %s (home: %s)\n' "$TARGET_USER" "$TARGET_HOME"
printf 'Interfaz:   %s\n' "${IFACE:-<autodetección>}"
printf 'Escaneo:    %s s\n' "$SECONDS_SCAN"
printf 'Red:        %s\n' "$([[ "$KEEP_NETWORK" == 1 ]] && echo 'no se toca NM/wpa_supplicant' || echo 'se pararán NM/wpa_supplicant')"

# ---------------------------------------------------------------------------
sec "1. ENTORNO"
run uname -a
run cat /etc/os-release
run date
run uptime
run free -m
run df -h "$TARGET_HOME"
if [[ -r /proc/device-tree/model ]]; then
  printf '\nModelo: %s\n' "$(tr -d '\0' </proc/device-tree/model)"
fi
run rfkill list
printf '\nConexiones activas (ss):\n'
command -v ss >/dev/null 2>&1 && run ss -tnp state established

# ---------------------------------------------------------------------------
sec "2. HERRAMIENTAS"

declare -A REQ=(
  [hcxdumptool]="captura (imprescindible)"
  [hcxpcapngtool]="conversión a .22000 (imprescindible)"
  [iw]="interfaces y monitor mode (imprescindible)"
  [ip]="gestión de enlaces (imprescindible)"
  [timeout]="límite de tiempo del escaneo (coreutils)"
  [aireplay-ng]="test de inyección (recomendado)"
  [airmon-ng]="alternativa a iw para monitor mode"
  [nmcli]="NetworkManager"
  [hashcat]="verificación opcional de hashes"
)

for tool in hcxdumptool hcxpcapngtool iw ip timeout aireplay-ng airmon-ng nmcli hashcat; do
  printf '\n%-14s ' "$tool"
  if command -v "$tool" >/dev/null 2>&1; then
    printf '%s\n' "$(command -v "$tool")"
    case "$tool" in
      ip) "$tool" -V 2>&1 | head -n 1 | sed 's/^/    /' ;;
      timeout) "$tool" --version 2>&1 | head -n 1 | sed 's/^/    /' ;;
      iw) printf '    (iw no expone versión; ver sección 4)\n' ;;
      airmon-ng | aireplay-ng) "$tool" --help 2>&1 | head -n 1 | sed 's/^/    /' ;;
      *) "$tool" -v 2>&1 | head -n 2 | sed 's/^/    /' ;;
    esac
  else
    printf 'NO ENCONTRADO (%s)\n' "${REQ[$tool]}"
    case "$tool" in
      hcxdumptool | hcxpcapngtool | iw | ip | timeout) fail "Falta $tool" ;;
      *) warn "Falta $tool: ${REQ[$tool]}" ;;
    esac
  fi
done

# ---------------------------------------------------------------------------
sec "3. ADAPTADORES"

run iw dev
run ip -br link
command -v lsusb >/dev/null 2>&1 && run lsusb

mapfile -t IFACES < <(iw dev 2>/dev/null | awk '/Interface/{print $2}')
if ((${#IFACES[@]} == 0)); then
  fail "No hay interfaces inalámbricas visibles con 'iw dev'"
else
  printf '\nInterfaces detectadas: %s\n' "${IFACES[*]}"
fi

phy_of() {
  iw dev "$1" info 2>/dev/null | awk '/wiphy/{print "phy"$2; exit}'
}

supports_monitor() {
  local ifc="$1" phy
  phy="$(phy_of "$ifc")"
  [[ -n "$phy" ]] || return 1
  iw phy "$phy" info 2>/dev/null | grep -A 12 'Supported interface modes' | grep -q 'monitor'
}

# ---------------------------------------------------------------------------
sec "4. SOPORTE DE MONITOR MODE (por interfaz)"

MON_CAPABLE=()
for ifc in "${IFACES[@]}"; do
  phy="$(phy_of "$ifc")"
  printf '\n--- %s (%s) ---\n' "$ifc" "${phy:-sin phy}"
  if [[ -n "$phy" ]]; then
    iw phy "$phy" info 2>/dev/null |
      sed -n '/Supported interface modes/,/^[[:space:]]*Band/p' |
      head -n 15
  fi
  if supports_monitor "$ifc"; then
    ok "$ifc declara monitor mode"
    MON_CAPABLE+=("$ifc")
  else
    warn "$ifc NO declara monitor mode"
  fi
done

run iw list

if [[ -z "$IFACE" ]]; then
  if ((${#MON_CAPABLE[@]})); then
    IFACE="${MON_CAPABLE[0]}"
    printf '\nAutodetectada: %s\n' "$IFACE"
    if ((${#MON_CAPABLE[@]} > 1)); then
      warn "Varias interfaces válidas (${MON_CAPABLE[*]}); se usa $IFACE"
    fi
  elif ((${#IFACES[@]})); then
    IFACE="${IFACES[0]}"
    warn "Ninguna interfaz declara monitor mode; se prueba igualmente $IFACE"
  fi
fi

if [[ -z "$IFACE" ]]; then
  fail "Sin interfaz que probar; se omiten los pasos 5-8"
else
  ORIG_TYPE="$(iw dev "$IFACE" info 2>/dev/null | awk '/type/{print $2; exit}')"
  printf '\nInterfaz elegida: %s (tipo actual: %s)\n' "$IFACE" "${ORIG_TYPE:-desconocido}"
fi

# ---------------------------------------------------------------------------
if [[ -n "$IFACE" ]]; then
  sec "5. ENTRAR EN MODO MONITOR"

  # Aviso si la sesión SSH viaja por la misma interfaz que vamos a tocar.
  if [[ -n "${SSH_CONNECTION:-}" ]]; then
    def_ifc="$(ip route show default 2>/dev/null | awk '{print $5; exit}')"
    if [[ "$def_ifc" == "$IFACE" ]]; then
      warn "SSH entra por $IFACE: al parar la red se cortará la sesión"
      warn "Usa --keep-network, Ethernet o consola serie si necesitas seguir conectado"
    fi
  fi

  if ((KEEP_NETWORK == 0)); then
    NM_WAS_ACTIVE="$(systemctl is-active NetworkManager 2>/dev/null || true)"
    WPA_WAS_ACTIVE="$(systemctl is-active wpa_supplicant 2>/dev/null || true)"
    printf 'NetworkManager=%s  wpa_supplicant=%s\n' "$NM_WAS_ACTIVE" "$WPA_WAS_ACTIVE"
    command -v nmcli >/dev/null 2>&1 && run nmcli device disconnect "$IFACE"
    [[ "$NM_WAS_ACTIVE" == active ]] && run systemctl stop NetworkManager
    [[ "$WPA_WAS_ACTIVE" == active ]] && run systemctl stop wpa_supplicant
  else
    warn "Se mantienen NM/wpa_supplicant; pueden reclamar la interfaz"
  fi

  run rfkill unblock wifi
  run ip link set "$IFACE" down
  run iw dev "$IFACE" set type monitor
  run ip link set "$IFACE" up
  run iw dev "$IFACE" info
  command -v iwconfig >/dev/null 2>&1 && run iwconfig "$IFACE"

  NEW_TYPE="$(iw dev "$IFACE" info 2>/dev/null | awk '/type/{print $2; exit}')"
  if [[ "$NEW_TYPE" == monitor ]]; then
    ok "$IFACE está en type monitor"
  else
    fail "No se pudo poner $IFACE en monitor (type actual: ${NEW_TYPE:-?})"
    warn "El chip/driver no soporta monitor mode o falta desbloquear rfkill"
  fi

  # -------------------------------------------------------------------------
  sec "6. TEST DE INYECCIÓN"

  if command -v aireplay-ng >/dev/null 2>&1; then
    printf '\n$ timeout 20 aireplay-ng --test %s\n' "$IFACE"
    inj_out="$(timeout 20 aireplay-ng --test "$IFACE" 2>&1)"
    inj_rc=$?
    printf '%s\n[salida: %d]\n' "$inj_out" "$inj_rc"
    if grep -qi 'Injection is working' <<<"$inj_out"; then
      ok "Inyección de tramas funcionando"
    else
      warn "Sin confirmación de inyección: podrás escuchar pero no hacer deauth"
    fi
  else
    warn "aireplay-ng no instalado: se omite el test de inyección"
  fi

  # -------------------------------------------------------------------------
  sec "7. ESCANEO CON hcxdumptool (${SECONDS_SCAN}s)"

  if ! command -v hcxdumptool >/dev/null 2>&1; then
    fail "hcxdumptool no está instalado (apt-get install hcxdumptool o compilar 7.x)"
  else
    # hcxdumptool gestiona el monitor mode por su cuenta: se devuelve la
    # interfaz a managed antes de lanzarlo.
    run ip link set "$IFACE" down
    run iw dev "$IFACE" set type managed
    run ip link set "$IFACE" up

    hcx_ver="$(hcxdumptool -v 2>&1 | head -n 1)"
    hcx_major="$(grep -oE '[0-9]+' <<<"$hcx_ver" | head -n 1)"
    printf '\nVersión: %s (major=%s)\n' "$hcx_ver" "${hcx_major:-?}"

    # Ejecuta el dialecto indicado (7.x o 6.x) y deja el rc en SCAN_RC.
    scan_with() {
      local dialect="$1"
      if [[ "$dialect" == "7" ]]; then
        run timeout -s INT --kill-after=5 "$SECONDS_SCAN" \
          hcxdumptool -i "$IFACE" -w "$PCAP" --rcascan=active
      else
        run timeout -s INT --kill-after=5 "$SECONDS_SCAN" \
          hcxdumptool -i "$IFACE" -o "$PCAP" --do_rcascan --enable_status=65
      fi
    }

    SCAN_RC=0
    if [[ "$hcx_major" =~ ^[0-9]+$ ]] && ((hcx_major >= 7)); then
      printf 'Dialecto: 7.x\n'
      scan_with 7
      SCAN_RC=$?
    elif [[ "$hcx_major" == "6" ]]; then
      printf 'Dialecto: 6.x\n'
      scan_with 6
      SCAN_RC=$?
    else
      warn "No se pudo determinar la versión; probando dialecto 7.x y luego 6.x"
      scan_with 7
      SCAN_RC=$?
      if [[ ! -s "$PCAP" ]]; then
        printf '\nSin captura con 7.x; reintentando con el dialecto 6.x\n'
        rm -f "$PCAP"
        scan_with 6
        SCAN_RC=$?
      fi
    fi

    if [[ -s "$PCAP" ]]; then
      ok "Captura escrita: $PCAP ($(du -h "$PCAP" | cut -f1))"
    else
      fail "hcxdumptool no generó captura (rc=$SCAN_RC)"
      warn "Revisa dmesg por errores del driver y que la interfaz soporte monitor"
    fi

    # -----------------------------------------------------------------------
    sec "8. CONVERSIÓN CON hcxpcapngtool"

    if ! command -v hcxpcapngtool >/dev/null 2>&1; then
      fail "hcxpcapngtool no está instalado"
    elif [[ -s "$PCAP" ]]; then
      printf '\n$ hcxpcapngtool -o %s %s\n' "$HS" "$PCAP"
      conv_out="$(hcxpcapngtool -o "$HS" "$PCAP" 2>&1)"
      conv_rc=$?
      printf '%s\n[salida: %d]\n' "$conv_out" "$conv_rc"

      grep -E 'EAPOL|PMKID' <<<"$conv_out" | tail -n 6 || true

      if [[ -s "$HS" ]]; then
        ok "Hashes convertidos: $HS"
      else
        warn "Sin handshakes/PMKID en la captura (normal en solo ${SECONDS_SCAN}s sin tráfico)"
        warn "La conversión y el pipeline funcionan aunque el fichero esté vacío"
      fi
    else
      warn "Se omite la conversión: no hay .pcapng"
    fi

    printf '\n$ dmesg | tail -n 60\n'
    dmesg 2>&1 | tail -n 60
  fi
fi

# `cleanup` restaura interfaz, servicios y escribe el resumen.
exit 0
