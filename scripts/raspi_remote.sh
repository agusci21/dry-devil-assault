#!/usr/bin/env bash
#
# Mitad remota de scripts/raspi_debug.sh. Se ejecuta en la Raspberry Pi.
#
# No se invoca a mano en el portátil: el script local lo copia con rsync y lo
# ejecuta por SSH. Los subcomandos son run, stop, logs, errors, installed y
# doctor. Para doctor se envía por stdin, así funciona incluso antes del primer
# rsync.
#
set -euo pipefail

REMOTE_DIR="${RASPI_REMOTE_DIR:-$PWD}"
DDS_PORT="${RASPI_DDS_PORT:-8181}"
START_PAUSED="${RASPI_START_PAUSED:-0}"
SERVICE="${RASPI_SERVICE:-dry_devil}"
PID_FILE="${REMOTE_DIR}/.dart_tool/raspi_debug.pid"
VM_SERVICE_FILE="${REMOTE_DIR}/.dart_tool/raspi_vmservice.txt"

info() { printf '→ %s\n' "$*"; }
warn() { printf '⚠ %s\n' "$*" >&2; }
die() { printf '✗ %s\n' "$*" >&2; exit 1; }

require_repo() {
  [[ -d "${REMOTE_DIR}" ]] || die "No existe ${REMOTE_DIR} en la Pi. Ejecuta primero: ./scripts/raspi_debug.sh sync"
  cd "${REMOTE_DIR}"
}

find_flutter() {
  local candidate
  for candidate in \
    "${RASPI_FLUTTER:-}" \
    "$(command -v flutter 2>/dev/null || true)" \
    "${HOME}/flutter/bin/flutter" \
    "${HOME}/development/flutter/bin/flutter" \
    "/opt/flutter/bin/flutter" \
    "/usr/local/flutter/bin/flutter"; do
    if [[ -n "${candidate}" && -x "${candidate}" ]]; then
      printf '%s\n' "${candidate}"
      return 0
    fi
  done
  return 1
}

target_user() {
  printf '%s\n' "${SUDO_USER:-${USER}}"
}

target_home() {
  local user
  user="$(target_user)"
  getent passwd "${user}" 2>/dev/null | cut -d: -f6 || printf '%s\n' "${HOME}"
}

# Elige el archivo de cookies X11 del usuario de escritorio. En Raspberry Pi
# OS suele ser ~/.Xauthority, pero con logind/lightdm también aparece como
# /run/user/<uid>/xauth_*.
pick_xauthority() {
  local user_home="$1" user_id="$2" candidate
  for candidate in "${user_home}/.Xauthority" /run/user/"${user_id}"/xauth_*; do
    if [[ -f "${candidate}" && -r "${candidate}" ]]; then
      export XAUTHORITY="${candidate}"
      return 0
    fi
  done
  return 1
}

# Localiza la sesión gráfica de la Pi. Prioriza loginctl (sesión activa real)
# y cae a /tmp/.X11-unix si no hay información de sesión.
detect_display() {
  local user uid home session display type active
  user="$(target_user)"
  uid="$(id -u "${user}" 2>/dev/null || id -u)"
  home="$(target_home)"

  if [[ -n "${DISPLAY:-}" ]]; then
    export GDK_BACKEND=x11
    if [[ -z "${XAUTHORITY:-}" ]]; then
      pick_xauthority "${home}" "${uid}" || true
    fi
    return 0
  fi

  if [[ -n "${WAYLAND_DISPLAY:-}" && -n "${XDG_RUNTIME_DIR:-}" ]]; then
    export GDK_BACKEND=wayland
    return 0
  fi

  if command -v loginctl >/dev/null 2>&1; then
    while read -r session; do
      [[ -n "${session}" ]] || continue
      active="$(loginctl show-session "${session}" -p Active --value 2>/dev/null || true)"
      [[ "${active}" == "yes" ]] || continue
      type="$(loginctl show-session "${session}" -p Type --value 2>/dev/null || true)"
      display="$(loginctl show-session "${session}" -p Display --value 2>/dev/null || true)"
      [[ -n "${display}" ]] || continue

      if [[ "${type}" == "x11" ]]; then
        export DISPLAY="${display}"
        export GDK_BACKEND=x11
        pick_xauthority "${home}" "${uid}" || true
        return 0
      fi
      if [[ "${type}" == "wayland" && "${uid}" != "0" ]]; then
        export XDG_RUNTIME_DIR="/run/user/${uid}"
        export WAYLAND_DISPLAY="${display}"
        export GDK_BACKEND=wayland
        return 0
      fi
    done < <(loginctl list-sessions --no-legend 2>/dev/null | awk '{print $1}')
  fi

  # Fallback X11: el primer socket X disponible.
  local socket number
  for socket in /tmp/.X11-unix/X*; do
    [[ -S "${socket}" ]] || continue
    number="${socket##*X}"
    export DISPLAY=":${number}"
    export GDK_BACKEND=x11
    pick_xauthority "${home}" "${uid}" || pick_xauthority "${HOME}" "$(id -u)" || true
    return 0
  done

  return 1
}

# Localiza el log sin conocer la configuración de Ajustes. Prioriza el log del
# servicio (.deb, root) y luego el directorio de datos de la app; si el
# operador eligió un directorio personalizado, la consola /debug es la fuente
# en vivo y este comando puede no encontrarlo.
resolve_log_file() {
  local candidate
  for candidate in \
    /var/log/dry_devil/dry_devil.log \
    "${HOME}/.local/share/dry_devil/dry_devil/logs/dry_devil.log" \
    "${HOME}/.local/share/dry_devil/logs/dry_devil.log" \
    /root/.local/share/dry_devil/dry_devil/logs/dry_devil.log; do
    if [[ -f "${candidate}" ]]; then
      printf '%s' "${candidate}"
      return 0
    fi
  done
  local found
  found="$(find "${HOME}/.local/share" /root/.local/share \
    -maxdepth 6 -type f -name dry_devil.log -print -quit 2>/dev/null || true)"
  printf '%s' "${found:-${HOME}/.local/share/dry_devil/logs/dry_devil.log}"
}

watch_vm_service() {
  local i
  # La primera compilación en una Zero 2 W puede tardar mucho; no cortamos la
  # espera antes de dos horas.
  for i in $(seq 1 7200); do
    if [[ -s "${VM_SERVICE_FILE}" ]]; then
      # VS Code espera esta línea para lanzar el attach justo cuando el VM
      # Service ya acepta conexiones.
      printf '\nRASPI_DEBUG_READY\n'
      return 0
    fi
    sleep 1
  done
}

cmd_run() {
  require_repo

  local flutter
  flutter="$(find_flutter)" || die "Flutter no está instalado en la Pi.
  Ejecuta una vez: ./scripts/raspi_debug.sh setup-flutter
  O define RASPI_FLUTTER=/ruta/al/bin/flutter."

  detect_display || die "No hay sesión gráfica accesible en la Pi.
  - Arranca el escritorio (X11/Wayland) y vuelve a intentarlo.
  - O lanza la variante X11: RASPI_X11=1 ./scripts/raspi_debug.sh run"

  # Con X11 forwarding la ventana se abre en el portátil; se limita al tamaño
  # del LCD para que no tape toda la pantalla. En la Pi se usa la detección
  # automática del monitor (fullscreen solo si es ≤ 480x320).
  if [[ "${RASPI_X11:-0}" == "1" ]]; then
    export DRY_DEVIL_WINDOW_WIDTH="${DRY_DEVIL_WINDOW_WIDTH:-480}"
    export DRY_DEVIL_WINDOW_HEIGHT="${DRY_DEVIL_WINDOW_HEIGHT:-320}"
  fi

  mkdir -p "${REMOTE_DIR}/.dart_tool"
  rm -f "${VM_SERVICE_FILE}" "${PID_FILE}"

  local args=(
    --suppress-analytics
    --no-version-check
    run
    -d linux
    --debug
    --dds-port="${DDS_PORT}"
    --disable-service-auth-codes
    --vmservice-out-file="${VM_SERVICE_FILE}"
  )
  if [[ "${START_PAUSED}" == "1" ]]; then
    args+=(--start-paused)
  fi

  info "Flutter: ${flutter}"
  info "Proyecto: ${REMOTE_DIR}"
  info "Pantalla: DISPLAY=${DISPLAY:-} WAYLAND_DISPLAY=${WAYLAND_DISPLAY:-} GDK_BACKEND=${GDK_BACKEND:-}"
  info "VM Service: 127.0.0.1:${DDS_PORT} (túnel SSH, sin auth codes)"
  info "Log: el configurado en Ajustes (predeterminado /var/log/dry_devil)"
  info "Compilando y arrancando la app en la Pi…"

  local marker_pid=""
  cleanup() {
    [[ -n "${marker_pid}" ]] && kill "${marker_pid}" 2>/dev/null || true
    rm -f "${PID_FILE}"
  }
  trap cleanup EXIT

  local status=0
  if [[ "${RASPI_SUDO:-0}" == "1" ]]; then
    local user home pub_cache
    user="$(target_user)"
    home="$(target_home)"
    pub_cache="${home}/.pub-cache"
    info "Ejecutando como root (sudo -n). HOME=/root, PUB_CACHE=${pub_cache}."
    sudo -v || die "No se pudo obtener sudo. Configura NOPASSWD o ejecuta sin RASPI_SUDO."
    watch_vm_service &
    marker_pid=$!
    (
      echo "${BASHPID}" >"${PID_FILE}"
      exec sudo -n env \
        DISPLAY="${DISPLAY:-}" \
        XAUTHORITY="${XAUTHORITY:-}" \
        WAYLAND_DISPLAY="${WAYLAND_DISPLAY:-}" \
        XDG_RUNTIME_DIR="${XDG_RUNTIME_DIR:-}" \
        GDK_BACKEND="${GDK_BACKEND:-}" \
        HOME=/root \
        PUB_CACHE="${pub_cache}" \
        PATH="${PATH}" \
        DRY_DEVIL_WINDOW_WIDTH="${DRY_DEVIL_WINDOW_WIDTH:-}" \
        DRY_DEVIL_WINDOW_HEIGHT="${DRY_DEVIL_WINDOW_HEIGHT:-}" \
        "${flutter}" "${args[@]}"
    ) || status=$?
  else
    watch_vm_service &
    marker_pid=$!
    (
      echo "${BASHPID}" >"${PID_FILE}"
      exec env \
        "${flutter}" "${args[@]}"
    ) || status=$?
  fi

  kill "${marker_pid}" 2>/dev/null || true
  marker_pid=""
  rm -f "${PID_FILE}"
  exit "${status}"
}

cmd_stop() {
  require_repo

  if [[ "${RASPI_SUDO:-0}" == "1" && "$(id -u)" -ne 0 ]]; then
    sudo -v || warn "No se pudo refrescar sudo; el cierre de la app root puede fallar."
  fi

  local user home target_uid target_gid
  user="$(target_user)"
  home="$(target_home)"
  target_uid="$(id -u "${user}" 2>/dev/null || id -u)"
  target_gid="$(id -g "${user}" 2>/dev/null || id -g)"

  if [[ -f "${PID_FILE}" ]]; then
    local pid
    pid="$(cat "${PID_FILE}" 2>/dev/null || true)"
    if [[ -n "${pid}" ]]; then
      kill -TERM "${pid}" 2>/dev/null || sudo -n kill -TERM "${pid}" 2>/dev/null || true
      sleep 1
      kill -KILL "${pid}" 2>/dev/null || sudo -n kill -KILL "${pid}" 2>/dev/null || true
    fi
    rm -f "${PID_FILE}" 2>/dev/null || sudo -n rm -f "${PID_FILE}" 2>/dev/null || true
  fi

  # El binario de la app puede sobrevivir si flutter run murió sin limpiar.
  pkill -TERM -f "${REMOTE_DIR}/build/linux/.*/bundle/dry_devil" 2>/dev/null || true
  sudo -n pkill -TERM -f "${REMOTE_DIR}/build/linux/.*/bundle/dry_devil" 2>/dev/null || true

  # Espera breve a que el VM Service libere el puerto del túnel.
  if command -v ss >/dev/null 2>&1; then
    local i
    for i in $(seq 1 10); do
      ss -ltn 2>/dev/null | awk '{print $4}' | grep -qE "[:.]${DDS_PORT}\$" || break
      sleep 1
    done
    if ss -ltn 2>/dev/null | awk '{print $4}' | grep -qE "[:.]${DDS_PORT}\$"; then
      warn "El puerto ${DDS_PORT} sigue ocupado en la Pi; puede ser otro proceso."
    fi
  fi

  # Si la sesión fue como root, devuelve los artefactos al usuario de la Pi.
  if [[ "${RASPI_SUDO:-0}" == "1" && "$(id -u)" -ne 0 ]]; then
    sudo -n chown -R "${target_uid}:${target_gid}" \
      "${REMOTE_DIR}/build" "${REMOTE_DIR}/.dart_tool" \
      "${home}/.pub-cache" 2>/dev/null || true
    local flutter_bin sdk_cache
    flutter_bin="$(find_flutter 2>/dev/null || true)"
    if [[ -n "${flutter_bin}" ]]; then
      sdk_cache="$(cd -- "$(dirname -- "${flutter_bin}")/.." && pwd)/bin/cache"
      if [[ -d "${sdk_cache}" ]]; then
        sudo -n chown -R "${target_uid}:${target_gid}" "${sdk_cache}" 2>/dev/null || true
      fi
    fi
  fi

  info "Ejecución remota detenida."
}

cmd_logs() {
  local log_file
  log_file="$(resolve_log_file)"
  [[ -f "${log_file}" ]] || die "Todavía no hay log en ${log_file}. Lanza la app en la Pi primero."
  exec tail -n 200 -F "${log_file}"
}

cmd_errors() {
  local log_file
  log_file="$(resolve_log_file)"
  [[ -f "${log_file}" ]] || die "Todavía no hay log en ${log_file}. Lanza la app en la Pi primero."
  grep -E '"level":"(error|fatal)"' "${log_file}" | tail -n 200 || true
}

cmd_clean() {
  require_repo
  rm -rf "${REMOTE_DIR}/build" "${REMOTE_DIR}/.dart_tool" 2>/dev/null ||
    sudo -n rm -rf "${REMOTE_DIR}/build" "${REMOTE_DIR}/.dart_tool" 2>/dev/null ||
    die "No se pudo borrar build/ y .dart_tool/ (¿los creó root? Prueba con sudo)."
  info "build/ y .dart_tool/ eliminados en ${REMOTE_DIR}."
}

cmd_installed() {
  if ! systemctl list-unit-files "${SERVICE}.service" >/dev/null 2>&1; then
    warn "No encuentro ${SERVICE}.service. Instala el .deb o ajusta RASPI_SERVICE."
  fi
  sudo -v || die "Se necesita sudo para reiniciar el servicio."
  sudo systemctl restart "${SERVICE}" || die "No se pudo reiniciar ${SERVICE}."
  info "Servicio ${SERVICE} reiniciado. Siguiendo journald (Ctrl+C para salir)…"
  exec sudo journalctl -u "${SERVICE}" -f -n 150 --no-pager
}

cmd_doctor() {
  local flutter=""
  flutter="$(find_flutter 2>/dev/null || true)"

  echo "Arquitectura : $(uname -m) / $(dpkg --print-architecture 2>/dev/null || echo '?')"
  echo "Kernel       : $(uname -r)"
  echo "Usuario SSH  : $(id -un) (uid $(id -u))"
  echo "Proyecto     : ${REMOTE_DIR}"
  if [[ -d "${REMOTE_DIR}" ]]; then
    echo "               existe; escritura: $([[ -w "${REMOTE_DIR}" ]] && echo sí || echo no)"
  else
    echo "               NO existe todavía (se crea con 'sync')"
  fi
  echo

  echo "== Flutter =="
  if [[ -n "${flutter}" ]]; then
    echo "Binario      : ${flutter}"
    "${flutter}" --version 2>&1 | head -n 4 || true
    local installed_version expected_version
    installed_version="$("${flutter}" --version 2>/dev/null | awk 'NR==1 {print $2}')"
    expected_version="${RASPI_EXPECTED_FLUTTER_VERSION:-}"
    if [[ -n "${expected_version}" && -n "${installed_version}" ]]; then
      if [[ "${installed_version}" == "${expected_version}" ]]; then
        echo "Versión      : ${installed_version} (coincide con el portátil)"
      else
        warn "Flutter ${installed_version} en la Pi ≠ ${expected_version} en el portátil."
        warn "El hot reload puede fallar. Iguala versiones con './scripts/raspi_debug.sh setup-flutter'."
      fi
    fi
    "${flutter}" config --list 2>/dev/null | grep -i 'enable-linux-desktop' || true
  else
    warn "Flutter no encontrado. Instálalo una vez con: ./scripts/raspi_debug.sh setup-flutter"
    echo "             Rutas comprobadas: PATH, ~/flutter, ~/development/flutter, /opt/flutter"
  fi
  echo

  echo "== Pantalla =="
  local saved_display="${DISPLAY:-}" saved_wayland="${WAYLAND_DISPLAY:-}" saved_runtime="${XDG_RUNTIME_DIR:-}"
  if detect_display; then
    echo "Sesión       : DISPLAY=${DISPLAY:-} WAYLAND_DISPLAY=${WAYLAND_DISPLAY:-} GDK_BACKEND=${GDK_BACKEND:-}"
    [[ -n "${XAUTHORITY:-}" ]] && echo "XAUTHORITY   : ${XAUTHORITY}"
  else
    warn "No hay sesión gráfica accesible. Conecta el LCD/escritorio o usa RASPI_X11=1."
  fi
  DISPLAY="${saved_display}"
  WAYLAND_DISPLAY="${saved_wayland}"
  XDG_RUNTIME_DIR="${saved_runtime}"
  echo

  echo "== Dependencias de Flutter Linux =="
  local cmd
  for cmd in clang cmake ninja pkg-config git; do
    if command -v "${cmd}" >/dev/null 2>&1; then
      echo "  ok   ${cmd}: $(command -v "${cmd}")"
    else
      echo "  FALTA ${cmd}"
    fi
  done
  if pkg-config --exists gtk+-3.0 2>/dev/null; then
    echo "  ok   gtk+-3.0 $(pkg-config --modversion gtk+-3.0)"
  else
    echo "  FALTA libgtk-3-dev"
  fi
  if pkg-config --exists lzma 2>/dev/null; then
    echo "  ok   liblzma"
  else
    echo "  FALTA liblzma-dev"
  fi
  echo

  echo "== Memoria y disco =="
  free -h 2>/dev/null || true
  df -h "${HOME}" 2>/dev/null | tail -n 1 || true
  local swap_kb
  swap_kb="$(awk '/SwapTotal/ {print $2}' /proc/meminfo 2>/dev/null || echo 0)"
  if [[ "${swap_kb}" -lt 524288 ]]; then
    warn "Swap < 512 MB. Compilar Flutter en una Zero 2 W (512 MB) puede quedarse sin memoria."
    echo "  Recomendado (temporal, hasta reiniciar):"
    echo "    sudo fallocate -l 2G /swapfile.drydevil && sudo chmod 600 /swapfile.drydevil"
    echo "    sudo mkswap /swapfile.drydevil && sudo swapon /swapfile.drydevil"
  fi
  echo

  echo "== Puertos y herramientas =="
  if command -v ss >/dev/null 2>&1; then
    if ss -ltn 2>/dev/null | awk '{print $4}' | grep -qE "[:.]${DDS_PORT}\$"; then
      warn "El puerto ${DDS_PORT} está ocupado en la Pi (¿una ejecución anterior?)."
    else
      echo "Puerto ${DDS_PORT}: libre."
    fi
  else
    echo "ss no disponible (paquete iproute2)."
  fi
  for cmd in rsync nmap hcxdumptool hcxpcapngtool iw nmcli; do
    if command -v "${cmd}" >/dev/null 2>&1; then
      echo "  ok   ${cmd}"
    else
      echo "  --   ${cmd} no instalado"
    fi
  done
  echo

  echo "== Servicio instalado =="
  systemctl is-active "${SERVICE}" 2>/dev/null || echo "${SERVICE}: inactivo o no instalado"
  echo "Log de depuración: ${LOG_FILE}"
  if sudo -n true 2>/dev/null; then
    echo "sudo -n      : disponible (nmap privilegiado funcionará sin contraseña)"
  else
    echo "sudo -n      : requiere contraseña; usa la variante root para nmap/privilegios"
  fi
}

main() {
  case "${1:-run}" in
    run) cmd_run ;;
    stop) cmd_stop ;;
    logs) cmd_logs ;;
    errors) cmd_errors ;;
    clean) cmd_clean ;;
    installed) cmd_installed ;;
    doctor) cmd_doctor ;;
    *) die "Subcomando remoto desconocido: ${1:-}. Usa run, stop, logs, errors, installed o doctor." ;;
  esac
}

main "$@"
