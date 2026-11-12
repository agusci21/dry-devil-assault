#!/usr/bin/env bash
#
# Auditoría única de captura de handshakes de Dry Devil.
#
# Un solo comando recolecta todo lo necesario para diagnosticar una captura:
# versión instalada, logs, interfaz/driver, procesos, archivos .cap/.pcapng/
# .hc22000, tipos de hash, conversión del último capture, hashcat/potfile y
# dmesg. Genera un único Markdown en la raíz del proyecto.
#
# Uso:
#   ./scripts/audit_handshake.sh
#   AUDIT_MODE=local ./scripts/audit_handshake.sh
#   RASPI_HOST=faci@192.168.1.50 ./scripts/audit_handshake.sh
#   RASPI_SUDO=1 ./scripts/audit_handshake.sh   # pide sudo una vez en la Pi
#   AUDIT_OUTPUT=/tmp/auditoria.md ./scripts/audit_handshake.sh
#
# Por defecto intenta SSH a faci@faci-pi-zero.local; si no responde, audita el
# equipo local. No cambia la interfaz, no activa monitor mode y no captura.
#
set -uo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd -- "${SCRIPT_DIR}/.." && pwd)"
RASPI_HOST="${RASPI_HOST:-faci@faci-pi-zero.local}"
AUDIT_MODE="${AUDIT_MODE:-auto}"
RASPI_SUDO="${RASPI_SUDO:-0}"
STAMP="$(date -u +%Y%m%dT%H%M%SZ)"
OUT="${AUDIT_OUTPUT:-${REPO_ROOT}/audit-handshake-${STAMP}.md}"
TMP="$(mktemp "${TMPDIR:-/tmp}/dry-devil-audit.XXXXXX")"
TMP_SCRIPT="$(mktemp "${TMPDIR:-/tmp}/dry-devil-audit-script.XXXXXX")"
trap 'rm -f "${TMP}" "${TMP_SCRIPT}"' EXIT

usage() {
  awk 'NR > 1 && /^#/ { sub(/^# ?/, ""); print; next } NR > 1 { exit }' \
    "${BASH_SOURCE[0]}"
}

while (($#)); do
  case "$1" in
    -h | --help) usage; exit 0 ;;
    --local) AUDIT_MODE=local ;;
    --remote) AUDIT_MODE=remote ;;
    --host)
      shift
      RASPI_HOST="${1:-}"
      ;;
    --output)
      shift
      OUT="${1:-}"
      ;;
    --*) echo "Opción desconocida: $1" >&2; exit 2 ;;
    *)
      RASPI_HOST="$1"
      ;;
  esac
  shift
done

[[ -n "${OUT}" ]] || { echo "Salida vacía." >&2; exit 2; }
mkdir -p "$(dirname -- "${OUT}")"

# ---------------------------------------------------------------------------
# Colector. Se ejecuta localmente o se envía por SSH con `declare -f`.
# ---------------------------------------------------------------------------
collect() {
  set -uo pipefail
  # El .deb arranca como root con PATH completo; un SSH de usuario suele
  # omitir /usr/sbin, donde viven airmon-ng/aireplay-ng.
  export PATH="/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin:${PATH:-}"

  have() { command -v "$1" >/dev/null 2>&1; }
  section() { printf '\n## %s\n' "$1"; }
  sub() { printf '\n### %s\n' "$1"; }

  run_cmd() {
    local label="$1"
    shift
    local rc=0 output
    printf '\n**%s**\n\n```text\n$ %s\n' "$label" "$*"
    output="$("$@" 2>&1)" || rc=$?
    printf '%s\n[salida: %d]\n```\n' "${output}" "${rc}"
  }

  ROOT=()
  if [[ "$(id -u)" -ne 0 ]]; then
    if sudo -n true >/dev/null 2>&1; then
      ROOT=(sudo -n)
    else
      printf '\n> Aviso: sin root no interactivo (`sudo -n`). Las secciones que requieren root pueden faltar.\n'
    fi
  fi

  run_root() {
    "${ROOT[@]}" "$@"
  }

  # `find` sobre /root y /var/log necesita los mismos privilegios que las
  # lecturas directas. Con ROOT vacío se ejecuta como el usuario actual.
  find_root() {
    "${ROOT[@]}" find "$@"
  }

  printf '## Equipo\n\n'
  printf -- '- Host: `%s`\n' "$(hostname 2>/dev/null || true)"
  printf -- '- Fecha: `%s`\n' "$(date -Is 2>/dev/null || date)"
  printf -- '- Usuario: `%s` (uid %s)\n' "$(id -un 2>/dev/null || true)" "$(id -u 2>/dev/null || true)"

  section "Sistema"
  run_cmd "uname -a" uname -a
  run_cmd "/etc/os-release" cat /etc/os-release
  if [[ -r /proc/device-tree/model ]]; then
    printf '\n**Modelo**\n\n```text\n%s\n```\n' "$(tr -d '\0' </proc/device-tree/model)"
  fi
  run_cmd "uptime" uptime
  run_cmd "free -h" free -h
  run_cmd "df -h" df -h

  section "Aplicación instalada"
  if have dpkg-query; then
    run_cmd "dpkg-query dry-devil" dpkg-query -W \
      -f='${Status}|${Version}|${Architecture}\n' dry-devil
  fi
  run_cmd "systemctl is-active dry_devil" systemctl is-active dry_devil
  run_root systemctl status dry_devil --no-pager -l
  run_cmd "systemctl cat dry_devil" systemctl cat dry_devil

  section "Herramientas"
  for tool in airmon-ng airodump-ng aireplay-ng hcxdumptool hcxpcapngtool \
    hashcat iw nmcli; do
    printf '\n**%s**\n\n' "$tool"
    if have "$tool"; then
      printf -- '- Ruta: `%s`\n' "$(command -v "$tool")"
      case "$tool" in
        airmon-ng | aireplay-ng) "$tool" --help 2>&1 | head -n 3 ;;
        airodump-ng) "$tool" --help 2>&1 | head -n 5 ;;
        hashcat) "$tool" --version 2>&1 | head -n 2 ;;
        iw) "$tool" --version 2>&1 | head -n 2 ;;
        nmcli) "$tool" --version 2>&1 | head -n 2 ;;
        *) "$tool" -v 2>&1 | head -n 3 ;;
      esac
    else
      printf -- '- NO ENCONTRADO\n'
    fi
  done

  section "Interfaces y driver"
  run_cmd "iw dev" iw dev
  run_cmd "ip -br link" ip -br link
  for iface in $(iw dev 2>/dev/null | awk '/Interface/{print $2}'); do
    sub "Driver de ${iface}"
    printf '```text\n'
    readlink -f "/sys/class/net/${iface}/device/driver" 2>&1 || true
    printf '```\n'
    run_cmd "iw dev ${iface} info" iw dev "${iface}" info
  done
  if have iw; then
    sub "Modos soportados"
    printf '```text\n'
    iw list 2>&1 | sed -n '/Supported interface modes/,/^[[:space:]]*Band/p' |
      head -n 40
    printf '```\n'
  fi
  run_cmd "rfkill list" rfkill list
  run_cmd "airmon-ng" airmon-ng
  if have nmcli; then
    run_cmd "nmcli device status" nmcli device status
  fi

  section "Procesos de captura"
  printf '```text\n'
  ps -eo pid,ppid,etime,stat,cmd 2>/dev/null |
    grep -E 'airodump|aireplay|airmon|hcxdump|dry_devil|hashcat' |
    grep -v grep || true
  printf '```\n'

  section "Archivos de captura"
  APP_DIRS=()
  for base in /root/.local/share /home/*/.local/share; do
    [[ -d "$base" ]] || continue
    while IFS= read -r dir; do
      [[ -n "$dir" ]] && APP_DIRS+=("$dir")
    done < <(find_root "$base" -maxdepth 4 -type d -name 'com.example.dry_devil' \
      -print 2>/dev/null || true)
  done

  HS_DIRS=()
  for dir in "${APP_DIRS[@]}"; do
    while IFS= read -r hs; do
      [[ -n "$hs" ]] && HS_DIRS+=("$hs")
    done < <(find_root "$dir" -maxdepth 4 -type d -name handshakes -print 2>/dev/null || true)
  done
  # Ruta conocida del .deb: sirve incluso si `find` no pudo entrar en /root.
  known_hs="/root/.local/share/com.example.dry_devil/dry_devil/handshakes"
  if run_root test -d "$known_hs" 2>/dev/null; then
    HS_DIRS+=("$known_hs")
  fi
  if ((${#HS_DIRS[@]} > 1)); then
    mapfile -t HS_DIRS < <(printf '%s\n' "${HS_DIRS[@]}" | sort -u)
  fi

  if ((${#HS_DIRS[@]} == 0)); then
    printf '\nNo se encontraron directorios `handshakes/`.\n'
    if ((${#ROOT[@]} == 0)); then
      printf '\n> Sin root no se puede leer `/root/.local/share/com.example.dry_devil`. Repetí con `RASPI_SUDO=1` (o `sudo` local) para incluir capturas y hashes.\n'
    fi
  else
    for hs in "${HS_DIRS[@]}"; do
      sub "Contenido de ${hs}"
      printf '```text\n'
      find_root "$hs" -maxdepth 2 -type f \
        -printf '%TY-%Tm-%TdT%TH:%TM:%TS %10s %p\n' 2>/dev/null |
        sort || true
      printf '```\n'

      printf '\n**Tipos de hash**\n\n```text\n'
      while IFS= read -r file; do
        [[ -f "$file" ]] || continue
        printf '%s\n' "$file"
        run_root awk -F'*' 'NF > 1 { c[$2]++ } END {
          for (k in c) printf "  WPA*%s: %d\n", k, c[k]
        }' "$file"
      done < <(find_root "$hs" -maxdepth 1 -type f \
        \( -name '*.hc22000' -o -name '*.22000' \) -print 2>/dev/null || true)
      printf '```\n'

      latest_cap="$(find_root "$hs" -maxdepth 2 -type f \
        \( -name '*.cap' -o -name '*.pcapng' \) \
        -printf '%T@ %s %p\n' 2>/dev/null | sort -n | tail -n 1 |
        cut -d' ' -f2- || true)"
      if [[ -n "$latest_cap" ]]; then
        cap_path="${latest_cap#* }"
        cap_size="${latest_cap%% *}"
        sub "Último capture"
        printf -- '- Ruta: `%s`\n- Tamaño: `%s` bytes\n' "$cap_path" "$cap_size"
        if have hcxpcapngtool; then
          tmp_hash="/tmp/dry_devil_audit_$$.hc22000"
          rm -f "$tmp_hash"
          printf '\n**Conversión en vivo**\n\n```text\n$ hcxpcapngtool -o %s %s\n' \
            "$tmp_hash" "$cap_path"
          run_root timeout 60 hcxpcapngtool -o "$tmp_hash" "$cap_path" 2>&1
          rc=$?
          printf '[salida: %d]\n' "$rc"
          if run_root test -s "$tmp_hash"; then
            printf '\nHashes: %s líneas\n' "$(run_root wc -l <"$tmp_hash")"
            run_root awk -F'*' 'NF > 1 { c[$2]++ } END {
              for (k in c) printf "WPA*%s: %d\n", k, c[k]
            }' "$tmp_hash"
            printf '\nPrimeras líneas:\n'
            run_root sed -n '1,10p' "$tmp_hash"
          else
            printf 'Sin hashes en este capture.\n'
          fi
          printf '```\n'
          run_root rm -f "$tmp_hash"
        fi
      fi
    done
  fi

  section "Logs de la aplicación"
  LOG_FILES=()
  for candidate in /var/log/dry_devil/dry_devil.log \
    /var/log/dry_devil/dry_devil_control.log \
    /root/.local/share/com.example.dry_devil/dry_devil/logs/dry_devil.log \
    /home/*/.local/share/com.example.dry_devil/dry_devil/logs/dry_devil.log; do
    [[ -f "$candidate" ]] && LOG_FILES+=("$candidate")
  done
  while IFS= read -r found; do
    [[ -n "$found" ]] && LOG_FILES+=("$found")
  done < <(find_root /var/log /root/.local/share /home -maxdepth 7 -type f \
    \( -name 'dry_devil.log' -o -name 'dry_devil_control.log' \) \
    -print 2>/dev/null || true)
  if ((${#LOG_FILES[@]} > 1)); then
    mapfile -t LOG_FILES < <(printf '%s\n' "${LOG_FILES[@]}" | sort -u)
  fi

  if ((${#LOG_FILES[@]} == 0)); then
    printf '\nNo se encontró log de la aplicación (`dry_devil*.log`).\n'
    if ((${#ROOT[@]} == 0)); then
      printf '\n> Repetí con `RASPI_SUDO=1` para leer el log root y `/var/log/dry_devil`.\n'
    fi
  else
    for log in "${LOG_FILES[@]}"; do
      sub "Archivo ${log}"
      printf '```text\n'
      run_root tail -n 500 "$log" 2>&1 || true
      printf '```\n'
      sub "Líneas handshake/error de ${log}"
      printf '```text\n'
      run_root grep -Ei 'handshake\.|process\.|error|fatal|failed|WPA handshake|hashCount' \
        "$log" 2>/dev/null | tail -n 400 || true
      printf '```\n'
    done
  fi

  sub "journalctl dry_devil"
  printf '```text\n'
  if have journalctl; then
    run_root journalctl -u dry_devil -n 700 --no-pager 2>&1 || true
  else
    printf 'journalctl no disponible\n'
  fi
  printf '```\n'

  sub "journalctl dry-devil-control"
  printf '```text\n'
  if have journalctl; then
    run_root journalctl -u dry-devil-control -n 100 --no-pager 2>&1 || true
  else
    printf 'journalctl no disponible\n'
  fi
  printf '```\n'

  section "Hashcat"
  POTFILES=()
  while IFS= read -r pot; do
    [[ -n "$pot" ]] && POTFILES+=("$pot")
  done < <(find_root /root /home -maxdepth 6 -type f \
    \( -name 'hashcat.potfile' -o -name '*.potfile' \) -print 2>/dev/null || true)
  if ((${#POTFILES[@]} == 0)); then
    printf '\nNo se encontraron potfiles de hashcat.\n'
  else
    for pot in "${POTFILES[@]}"; do
      sub "Potfile ${pot}"
      printf '```text\n'
      run_root wc -l "$pot" 2>&1 || true
      run_root tail -n 30 "$pot" 2>&1 || true
      printf '```\n'
    done
  fi

  if have hashcat && ((${#HS_DIRS[@]} > 0)); then
    for hs in "${HS_DIRS[@]}"; do
      latest_hash="$(find_root "$hs" -maxdepth 1 -type f \
        \( -name '*.hc22000' -o -name '*.22000' \) \
        -printf '%T@ %p\n' 2>/dev/null | sort -n | tail -n 1 |
        cut -d' ' -f2- || true)"
      [[ -n "$latest_hash" ]] || continue
      sub "hashcat --show ${latest_hash}"
      printf '```text\n'
      run_root timeout 30 hashcat --show -m 22000 "$latest_hash" 2>&1 |
        head -n 40 || true
      printf '```\n'
    done
  fi

  section "Kernel"
  if have dmesg; then
    sub "dmesg"
    printf '```text\n'
    run_root dmesg 2>&1 | tail -n 180 || true
    printf '```\n'
  fi
  if have journalctl; then
    sub "journalctl -k"
    printf '```text\n'
    run_root journalctl -k -n 180 --no-pager 2>&1 || true
    printf '```\n'
  fi

  section "Hallazgos automáticos"
  printf '\n**Patrones relevantes en logs**\n\n```text\n'
  {
    for log in "${LOG_FILES[@]}"; do
      run_root grep -Ein 'EOPNOTSUPP|failed to set|not supported|WPA handshake|hashCount|exitCode: -9|airmon_start_failed|monitor|conversion|deauth' \
        "$log" 2>/dev/null | tail -n 200 || true
    done
  } | tail -n 300
  printf '```\n'
}

# ---------------------------------------------------------------------------
# Cabecera local
# ---------------------------------------------------------------------------
{
  printf '# Auditoría Dry Devil — handshakes\n\n'
  printf -- '- Generado: `%s`\n' "$(date -Is)"
  printf -- '- Repositorio: `%s`\n' "$REPO_ROOT"
  printf -- '- Host objetivo: `%s`\n' "$RASPI_HOST"
  printf -- '- Modo solicitado: `%s`\n' "$AUDIT_MODE"
  printf '\n## Repositorio local\n\n```text\n'
  git -C "$REPO_ROOT" status --short 2>&1 || true
  git -C "$REPO_ROOT" log -1 --oneline 2>&1 || true
  printf '```\n'
} >"$OUT"

if [[ "$AUDIT_MODE" == "auto" ]]; then
  if ssh -o BatchMode=yes -o ConnectTimeout=5 "$RASPI_HOST" true \
    >/dev/null 2>&1; then
    AUDIT_MODE=remote
  else
    AUDIT_MODE=local
  fi
fi

if [[ "$AUDIT_MODE" == "remote" && "$RASPI_SUDO" != "1" && -t 0 ]]; then
  read -r -p "¿Leer /root y /var/log con sudo en la Pi? [S/n] " answer || true
  case "${answer:-S}" in
    [Nn]*) ;;
    *) RASPI_SUDO=1 ;;
  esac
fi

{
  printf '\n## Modo de recolección\n\n'
  if [[ "$AUDIT_MODE" == "remote" ]]; then
    printf 'Remoto por SSH: `%s`\n' "$RASPI_HOST"
  else
    printf 'Local: `%s`\n' "$(hostname 2>/dev/null || true)"
  fi
} >>"$OUT"

echo "→ Recolectando auditoría (${AUDIT_MODE})…"
if [[ "$AUDIT_MODE" == "remote" ]]; then
  if [[ "$RASPI_SUDO" == "1" ]]; then
    echo "→ Autenticando sudo en ${RASPI_HOST} (una vez)…"
    remote_script="/tmp/dry-devil-audit-${STAMP}-$$.sh"
    { declare -f collect; echo collect; } >"$TMP_SCRIPT"
    if ! scp -q -o ConnectTimeout=10 "$TMP_SCRIPT" \
      "${RASPI_HOST}:${remote_script}"; then
      {
        printf '\n> ERROR: no se pudo copiar el colector a %s.\n' "$RASPI_HOST"
      } >>"$OUT"
      echo "✗ No se pudo copiar el colector a ${RASPI_HOST}." >&2
      exit 1
    fi
    # El script se copia antes de `sudo -v` para que sudo lea la contraseña
    # desde la terminal y no consuma el propio colector por stdin.
    if ! ssh -tt -o ConnectTimeout=10 "$RASPI_HOST" \
      "sudo -v && sudo -n bash '${remote_script}'" >"$TMP" 2>&1; then
      ssh -o ConnectTimeout=10 "$RASPI_HOST" "rm -f '${remote_script}'" \
        >/dev/null 2>&1 || true
      {
        printf '\n> ERROR: falló la recolección remota por SSH/sudo.\n\n'
        printf '```text\n'
        cat "$TMP"
        printf '```\n'
      } >>"$OUT"
      echo "✗ No se pudo recolectar en ${RASPI_HOST}. Se guardó el error en ${OUT}" >&2
      exit 1
    fi
    ssh -o ConnectTimeout=10 "$RASPI_HOST" "rm -f '${remote_script}'" \
      >/dev/null 2>&1 || true
    # ssh -tt devuelve CRLF; el Markdown no los necesita.
    tr -d '\r' <"$TMP" >"${TMP}.clean"
    mv "${TMP}.clean" "$TMP"
  elif ! { declare -f collect; echo collect; } |
    ssh -o ConnectTimeout=10 "$RASPI_HOST" 'bash -s' >"$TMP" 2>&1; then
    {
      printf '\n> ERROR: falló la recolección remota por SSH.\n\n'
      printf '```text\n'
      cat "$TMP"
      printf '```\n'
    } >>"$OUT"
    echo "✗ No se pudo recolectar en ${RASPI_HOST}. Se guardó el error en ${OUT}" >&2
    exit 1
  fi
else
  collect >"$TMP" 2>&1
fi

cat "$TMP" >>"$OUT"

{
  printf '\n## Resumen\n\n'
  printf -- '- Documento: `%s`\n' "$OUT"
  printf -- '- Recolección: `%s`\n' "$AUDIT_MODE"
  printf -- '- Para analizar: abrí este archivo y buscá `## Hallazgos automáticos`.\n'
} >>"$OUT"

echo "✓ Auditoría lista: ${OUT}"
