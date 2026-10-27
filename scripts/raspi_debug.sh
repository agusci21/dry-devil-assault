#!/usr/bin/env bash
#
# Depuración remota de Dry Devil en la Raspberry Pi por SSH.
#
# El portátil compila el hot reload (flutter attach) y la Pi ejecuta la app en
# su pantalla. El VM Service viaja por un túnel SSH en 127.0.0.1:8181, así que
# no hay que exponer ningún puerto en la red local.
#
# Uso:
#   ./scripts/raspi_debug.sh doctor          # comprueba SSH, Flutter, pantalla…
#   ./scripts/raspi_debug.sh setup-key       # instala tu clave SSH en la Pi
#   ./scripts/raspi_debug.sh setup-flutter   # instala Flutter en la Pi (una vez)
#   ./scripts/raspi_debug.sh run             # sync + flutter run remoto
#   ./scripts/raspi_debug.sh stop            # para la app remota
#   ./scripts/raspi_debug.sh sync            # solo sincroniza el proyecto
#   ./scripts/raspi_debug.sh clean           # borra build/ y .dart_tool/ en la Pi
#   ./scripts/raspi_debug.sh terminal        # terminal interactiva en la Pi
#   ./scripts/raspi_debug.sh logs            # tail del log de la app
#   ./scripts/raspi_debug.sh errors          # solo errores/fatales del log
#   ./scripts/raspi_debug.sh installed       # journalctl del .deb instalado
#
# Variables de entorno:
#   RASPI_HOST        destino SSH        (faci@faci-pi-zero.local)
#   RASPI_PORT        puerto SSH         (22)
#   RASPI_REMOTE_DIR  ruta en la Pi      (misma ruta absoluta que el portátil)
#   RASPI_DDS_PORT    puerto VM/túnel    (8181)
#   RASPI_SUDO        1 = ejecutar como root con sudo -n (0)
#   RASPI_X11         1 = mostrar la app en el portátil con X11 (0)
#   RASPI_START_PAUSED 1 = arrancar la app pausada (0)
#   RASPI_FLUTTER     ruta al SDK Flutter en la Pi (autodetectado)
#   RASPI_FLUTTER_VERSION  versión a instalar en setup-flutter (la del portátil)
#   RASPI_SSH_KEY     clave SSH privada (por defecto la de ~/.ssh)
#
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd -- "${SCRIPT_DIR}/.." && pwd)"

RASPI_HOST="${RASPI_HOST:-faci@faci-pi-zero.local}"
RASPI_PORT="${RASPI_PORT:-22}"
RASPI_REMOTE_DIR="${RASPI_REMOTE_DIR:-$REPO_ROOT}"
RASPI_DDS_PORT="${RASPI_DDS_PORT:-8181}"

RASPI_SUDO="${RASPI_SUDO:-0}"
RASPI_X11="${RASPI_X11:-0}"
RASPI_START_PAUSED="${RASPI_START_PAUSED:-0}"
RASPI_FLUTTER="${RASPI_FLUTTER:-}"
RASPI_SSH_KEY="${RASPI_SSH_KEY:-}"
RASPI_SERVICE="${RASPI_SERVICE:-dry_devil}"

# Socket de ControlMaster: una sola contraseña por sesión y conexiones
# reutilizadas entre sync, run, stop y las tareas de VS Code.
SOCKET_KEY="$(printf '%s' "${RASPI_HOST}|${RASPI_REMOTE_DIR}" | sha256sum | cut -c1-12)"
CONTROL_PATH="${TMPDIR:-/tmp}/dd-raspi-${UID}-${SOCKET_KEY}"

SSH_BASE=(
  -p "${RASPI_PORT}"
  -o ConnectTimeout=10
  -o ControlMaster=auto
  -o "ControlPath=${CONTROL_PATH}"
  -o ControlPersist=600
  -o ServerAliveInterval=30
  -o ServerAliveCountMax=3
)
if [[ -n "${RASPI_SSH_KEY}" ]]; then
  SSH_BASE+=(-i "${RASPI_SSH_KEY}")
fi

info() { printf '→ %s\n' "$*"; }
warn() { printf '⚠ %s\n' "$*" >&2; }
die() { printf '✗ %s\n' "$*" >&2; exit 1; }

usage() {
  awk 'NR == 1 { next } /^#/ { sub(/^# ?/, ""); print; next } { exit }' "${BASH_SOURCE[0]}"
}

require_local() {
  local cmd
  for cmd in ssh; do
    command -v "$cmd" >/dev/null 2>&1 || die "Falta '$cmd' en el portátil."
  done
}

ssh_run() {
  ssh -T "${SSH_BASE[@]}" "${RASPI_HOST}" "$@"
}

ssh_tty() {
  ssh -t "${SSH_BASE[@]}" "${RASPI_HOST}" "$@"
}

ensure_connection() {
  require_local
  if ! ssh_run 'true'; then
    cat >&2 <<EOF
✗ No se pudo conectar por SSH con ${RASPI_HOST}.

  - ¿Está encendida y responde ${RASPI_HOST%%.*}?
  - Instala la clave una vez (te pedirá la contraseña):
      ./scripts/raspi_debug.sh setup-key
  - O prueba manualmente:
      ssh ${RASPI_HOST}
EOF
    exit 1
  fi
}

# Construye el comando remoto con el entorno de depuración. Se usa `printf %q`
# para que rutas y valores con espacios no rompan el shell remoto.
remote_env() {
  REMOTE_ENV=(
    "RASPI_REMOTE_DIR=${RASPI_REMOTE_DIR}"
    "RASPI_DDS_PORT=${RASPI_DDS_PORT}"
    "RASPI_SUDO=${RASPI_SUDO}"
    "RASPI_X11=${RASPI_X11}"
    "RASPI_START_PAUSED=${RASPI_START_PAUSED}"
    "RASPI_SERVICE=${RASPI_SERVICE}"
  )
  if [[ -n "${RASPI_FLUTTER}" ]]; then
    REMOTE_ENV+=("RASPI_FLUTTER=${RASPI_FLUTTER}")
  fi
}

build_remote_cmd() {
  local subcommand="$1"
  remote_env
  local cmd
  cmd="cd $(printf '%q' "${RASPI_REMOTE_DIR}") && exec env"
  local item
  for item in "${REMOTE_ENV[@]}"; do
    cmd+=" $(printf '%q' "${item}")"
  done
  cmd+=" bash scripts/raspi_remote.sh $(printf '%q' "${subcommand}")"
  printf '%s' "${cmd}"
}

# ---------------------------------------------------------------------------
# Sincronización
# ---------------------------------------------------------------------------

sync_files() {
  info "Sincronizando ${REPO_ROOT} → ${RASPI_HOST}:${RASPI_REMOTE_DIR} ..."
  ssh_run "mkdir -p $(printf '%q' "${RASPI_REMOTE_DIR}")"

  # Se excluyen artefactos generados: la Pi conserva su build arm64 y su pub
  # cache, y el portátil no pisa binarios x86_64.
  local excludes=(
    --exclude=.git
    --exclude=.dart_tool
    --exclude=build
    --exclude=coverage
    --exclude=dist
    --exclude=.vscode
    --exclude=.opencode
    --exclude=.github
    --exclude=linux/flutter/ephemeral
    --exclude=.flutter-plugins-dependencies
  )

  if ssh_run 'command -v rsync >/dev/null 2>&1'; then
    command -v rsync >/dev/null 2>&1 || die "La Pi tiene rsync pero el portátil no."
    rsync -az --delete --human-readable \
      "${excludes[@]}" \
      -e "ssh ${SSH_BASE[*]}" \
      "${REPO_ROOT}/" "${RASPI_HOST}:${RASPI_REMOTE_DIR}/"
  else
    warn "rsync no está instalado en la Pi; usando tar (no borra archivos obsoletos)."
    warn "Instálalo con: ssh ${RASPI_HOST} 'sudo apt-get install -y rsync'"
    tar -C "${REPO_ROOT}" -czf - \
      --exclude='./.git' \
      --exclude='./.dart_tool' \
      --exclude='./build' \
      --exclude='./coverage' \
      --exclude='./dist' \
      --exclude='./.vscode' \
      --exclude='./.opencode' \
      --exclude='./.github' \
      --exclude='./linux/flutter/ephemeral' \
      --exclude='./.flutter-plugins-dependencies' \
      . | ssh_run "tar -xzf - -C $(printf '%q' "${RASPI_REMOTE_DIR}")"
  fi
}

# ---------------------------------------------------------------------------
# Comprobaciones de puerto
# ---------------------------------------------------------------------------

port_in_use_local() {
  local port="$1"
  command -v ss >/dev/null 2>&1 || return 1
  ss -ltn 2>/dev/null | awk '{print $4}' | grep -qE "[:.]${port}$"
}

port_in_use_remote() {
  local port="$1"
  ssh_run "command -v ss >/dev/null 2>&1 && ss -ltn 2>/dev/null | awk '{print \$4}' | grep -qE '[:.]${port}\$'" >/dev/null 2>&1
}

check_ports() {
  if port_in_use_local "${RASPI_DDS_PORT}"; then
    die "El puerto local ${RASPI_DDS_PORT} ya está ocupado.
  Cambia RASPI_DDS_PORT y el vmServiceUri de .vscode/launch.json,
  o cierra el proceso que lo usa: ss -ltnp | grep ${RASPI_DDS_PORT}"
  fi
  if port_in_use_remote "${RASPI_DDS_PORT}"; then
    die "El puerto ${RASPI_DDS_PORT} ya está ocupado en la Pi.
  Puede ser una ejecución anterior: ./scripts/raspi_debug.sh stop
  O usa otro puerto (RASPI_DDS_PORT + vmServiceUri de launch.json)."
  fi
}

# ---------------------------------------------------------------------------
# Subcomandos
# ---------------------------------------------------------------------------

cmd_help() {
  usage
}

cmd_sync() {
  ensure_connection
  sync_files
  info "Proyecto sincronizado."
}

cmd_run() {
  ensure_connection
  check_ports
  sync_files

  local ssh_args=(-o ExitOnForwardFailure=yes -t -L "${RASPI_DDS_PORT}:127.0.0.1:${RASPI_DDS_PORT}")
  if [[ "${RASPI_X11}" == "1" ]]; then
    ssh_args+=(-X)
    info "X11 activado: la ventana se mostrará en el portátil (480x320)."
  fi

  info "Túnel: 127.0.0.1:${RASPI_DDS_PORT} (portátil) → 127.0.0.1:${RASPI_DDS_PORT} (Pi)."
  info "Lanzando la app en la Pi. Este terminal queda enlazado con 'flutter run'."
  info "Dentro del terminal: r = hot reload, R = hot restart, q = salir."
  info "Al terminar la sesión de VS Code se ejecuta 'stop' automáticamente."

  exec ssh "${ssh_args[@]}" "${SSH_BASE[@]}" "${RASPI_HOST}" "$(build_remote_cmd run)"
}

cmd_stop() {
  # Best effort: si la Pi está apagada o sin red, no debe romper el postDebugTask.
  remote_env
  local cmd
  cmd="cd $(printf '%q' "${RASPI_REMOTE_DIR}") 2>/dev/null || exit 0; exec env"
  local item
  for item in "${REMOTE_ENV[@]}"; do
    cmd+=" $(printf '%q' "${item}")"
  done
  cmd+=" bash scripts/raspi_remote.sh stop"
  if [[ "${RASPI_SUDO}" == "1" ]]; then
    ssh_tty "${cmd}" || true
  else
    ssh_run "${cmd}" >/dev/null 2>&1 || true
  fi
  ssh -O exit "${SSH_BASE[@]}" "${RASPI_HOST}" >/dev/null 2>&1 || true
}

cmd_terminal() {
  ensure_connection
  info "Terminal SSH interactiva con ${RASPI_HOST}. Escribe 'exit' para volver."
  ssh_tty "cd $(printf '%q' "${RASPI_REMOTE_DIR}") && exec bash -l"
}

cmd_logs() {
  ensure_connection
  ssh_tty "$(build_remote_cmd logs)"
}

cmd_errors() {
  ensure_connection
  ssh_run "$(build_remote_cmd errors)"
}

cmd_clean() {
  ensure_connection
  info "Borrando build/ y .dart_tool/ en la Pi (la próxima ejecución recompila)…"
  ssh_run "$(build_remote_cmd clean)"
}

cmd_installed() {
  ensure_connection
  info "Reiniciando ${RASPI_SERVICE} y siguiendo journald (Ctrl+C para salir)..."
  ssh_tty "$(build_remote_cmd installed)"
}

cmd_doctor() {
  require_local
  local flutter_version=""
  echo "== Portátil =="
  if command -v flutter >/dev/null 2>&1; then
    flutter --version | head -n 1
    flutter_version="$(flutter --version | awk 'NR==1 {print $2}')"
  else
    warn "flutter no está en PATH en el portátil."
  fi
  if port_in_use_local "${RASPI_DDS_PORT}"; then
    warn "El puerto local ${RASPI_DDS_PORT} está ocupado (el run fallará)."
  else
    echo "Puerto local ${RASPI_DDS_PORT}: libre."
  fi

  echo
  echo "== Raspberry Pi (${RASPI_HOST}) =="
  if ! ssh -T "${SSH_BASE[@]}" "${RASPI_HOST}" \
    "RASPI_REMOTE_DIR=$(printf '%q' "${RASPI_REMOTE_DIR}") \
     RASPI_EXPECTED_FLUTTER_VERSION=$(printf '%q' "${flutter_version}") \
     bash -s doctor" \
    <"${SCRIPT_DIR}/raspi_remote.sh"; then
    die "El diagnóstico remoto falló. Revisa la conexión SSH y la clave."
  fi
}

cmd_setup_key() {
  require_local
  local key="${RASPI_SSH_KEY:-${HOME}/.ssh/id_ed25519}"
  if [[ ! -f "${key}" && ! -f "${key}.pub" ]]; then
    info "No hay clave ed25519; generando ${key} sin passphrase para automatizar el arranque."
    ssh-keygen -t ed25519 -f "${key}" -N "" -C "dry-devil-raspi"
  fi
  local pub="${key}.pub"
  [[ -f "${pub}" ]] || pub="${key}"
  [[ -f "${pub}" ]] || die "No encontré la clave pública ${pub}."

  info "Instalando ${pub} en ${RASPI_HOST} (te pedirá la contraseña de la Pi)..."
  ssh-copy-id -i "${pub}" -p "${RASPI_PORT}" "${RASPI_HOST}"

  if ssh -T -o BatchMode=yes -p "${RASPI_PORT}" "${RASPI_HOST}" 'true' 2>/dev/null; then
    info "Clave SSH instalada. Los lanzamientos de VS Code ya no pedirán contraseña."
  else
    warn "ssh-copy-id terminó, pero la conexión sin contraseña aún falla. Revisa ~/.ssh/authorized_keys en la Pi."
  fi
}

cmd_setup_flutter() {
  require_local
  local version="${RASPI_FLUTTER_VERSION:-}"
  if [[ -z "${version}" ]]; then
    command -v flutter >/dev/null 2>&1 || die "Instala Flutter en el portátil antes de preparar la Pi."
    version="$(flutter --version | awk 'NR==1 {print $2}')"
  fi
  [[ -n "${version}" ]] || die "No pude detectar la versión de Flutter del portátil."

  ensure_connection
  sync_files
  info "Preparando Flutter ${version} en la Pi (puede tardar varios minutos)..."
  ssh_tty "cd $(printf '%q' "${RASPI_REMOTE_DIR}") && exec env \
    RASPI_FLUTTER_VERSION=$(printf '%q' "${version}") \
    RASPI_REMOTE_DIR=$(printf '%q' "${RASPI_REMOTE_DIR}") \
    bash scripts/raspi_setup_flutter.sh"
}

main() {
  local command="${1:-help}"
  if [[ $# -gt 0 ]]; then
    shift
  fi
  case "${command}" in
    help|-h|--help) cmd_help ;;
    doctor) cmd_doctor "$@" ;;
    setup-key) cmd_setup_key "$@" ;;
    setup-flutter) cmd_setup_flutter "$@" ;;
    sync) cmd_sync "$@" ;;
    run) cmd_run "$@" ;;
    stop) cmd_stop "$@" ;;
    terminal|ssh) cmd_terminal "$@" ;;
    logs) cmd_logs "$@" ;;
    errors) cmd_errors "$@" ;;
    clean) cmd_clean "$@" ;;
    installed) cmd_installed "$@" ;;
    *) die "Subcomando desconocido: ${command}. Usa './scripts/raspi_debug.sh help'." ;;
  esac
}

main "$@"
