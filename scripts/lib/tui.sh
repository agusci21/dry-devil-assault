#!/usr/bin/env bash
#
# tui.sh — menús de texto y utilidades SSH para los scripts de Dry Devil.
#
# Uso:
#   source scripts/lib/tui.sh
#   dd_tui_select_multi "Título" "opción 1" "opción 2" ...
#   dd_tui_select_one   "Título" "opción 1" "opción 2" ...
#   dd_ssh_hosts [ruta_config]
#
# Variables:
#   HOME        usado por dd_ssh_hosts cuando no se pasa una ruta
#               (default: $HOME/.ssh/config).
#   _dd_tui_*   estado interno de los menús; no tocar desde el llamador.
#
# Comportamiento:
#   - Las funciones TUI sólo actúan con TTY en stdin y stderr (stderr es donde
#     se dibuja el menú). stdout queda limpio para capturar las opciones. Sin
#     TTY no tocan `stty` y devuelven 2 para que el llamador use su fallback.
#   - El menú se dibuja en stderr y redibuja en el lugar (sin limpiar toda la
#     pantalla); stdout queda limpio para las opciones elegidas.
#   - multi: todas las opciones arrancan marcadas. Espacio alterna, `a` marca
#     todas y `n` desmarca todas. Enter no confirma si no hay ninguna marcada.
#   - Navegación: ↑/↓ o k/j. Cancelar: q o ESC (devuelve 3).
#   - Ctrl-C restaura la terminal y devuelve 130; SIGTERM devuelve 143.
#   - La terminal se restaura con un trap idempotente (EXIT/INT/TERM): echo
#     encendido y cursor visible.
#
# Códigos de retorno:
#   0    confirmado (las opciones salen por stdout, una por línea)
#   1    error de uso (sin opciones)
#   2    no hay TTY interactiva
#   3    cancelado por el operador
#   130  interrumpido con Ctrl-C
#   143  terminado con SIGTERM
#
# Ejemplos:
#   source scripts/lib/tui.sh
#
#   # Menú múltiple: imprime sólo las opciones marcadas.
#   dd_tui_select_multi "Equipos" alpha beta gamma
#
#   # Menú simple: imprime la opción confirmada.
#   if dd_tui_select_one "Interfaz" eth0 wlan0; then
#     echo "interfaz elegida"
#   fi
#
#   # Hosts del config SSH: alias, user, hostname y port (TSV).
#   while IFS=$'\t' read -r alias user host port; do
#     printf '%s -> %s@%s:%s\n' "$alias" "$user" "$host" "${port:-22}"
#   done < <(dd_ssh_hosts)
#
# Nota: se puede capturar la salida con `mapfile`; el menú detecta la TTY por
# stdin/stderr, así que redirigir stdout no lo desactiva.
#
# Se puede sourcear con `set -euo pipefail` en el llamador: esta lib no
# modifica opciones del shell ni define traps fuera de sus subshells.

# ---------------------------------------------------------------------------
# Utilidades internas
# ---------------------------------------------------------------------------

# ¿Hay una terminal interactiva para el menú? (stdin y stderr TTY)
# stdout queda libre para que el llamador capture las opciones elegidas.
dd_tui_available() {
  [[ -t 0 && -t 2 ]]
}

# Prepara la terminal dentro del subshell del menú.
_dd_tui_prepare_term() {
  _dd_tui_saved_stty="$(stty -g <&0 2>/dev/null || true)"
  _dd_tui_dirty=1
  _dd_tui_drawn=0
  trap '_dd_tui_on_exit' EXIT
  trap '_dd_tui_on_signal INT' INT
  trap '_dd_tui_on_signal TERM' TERM
  stty -echo <&0 2>/dev/null || true
  printf '\033[?25l' >&2 || true
}

# Restaura terminal y cursor. Idempotente.
_dd_tui_teardown() {
  if [[ "${_dd_tui_dirty:-0}" -eq 0 ]]; then
    return 0
  fi
  _dd_tui_dirty=0
  _dd_tui_clear_frame
  if [[ -n "${_dd_tui_saved_stty:-}" ]]; then
    stty "$_dd_tui_saved_stty" <&0 2>/dev/null || stty echo <&0 2>/dev/null || true
  else
    stty echo <&0 2>/dev/null || true
  fi
  printf '\033[?25h' >&2 || true
}

_dd_tui_on_exit() {
  _dd_tui_teardown
  trap - EXIT
}

_dd_tui_on_signal() {
  _dd_tui_teardown
  if [[ "${1:-INT}" == "TERM" ]]; then
    exit 143
  fi
  exit 130
}

# Sube al inicio de la última línea dibujada.
_dd_tui_frame_top() {
  if [[ "${_dd_tui_drawn:-0}" -le 0 ]]; then
    return 0
  fi
  printf '\033[%dA' "$_dd_tui_drawn" >&2
  printf '\r' >&2
}

# Borra el marco previo sin limpiar el resto de la pantalla.
_dd_tui_clear_frame() {
  local k
  if [[ "${_dd_tui_drawn:-0}" -le 0 ]]; then
    return 0
  fi
  _dd_tui_frame_top
  for (( k=0; k<_dd_tui_drawn; k++ )); do
    printf '\033[2K' >&2
    if (( k < _dd_tui_drawn - 1 )); then
      printf '\n' >&2
    fi
  done
  printf '\r' >&2
  if (( _dd_tui_drawn > 1 )); then
    printf '\033[%dA' "$((_dd_tui_drawn - 1))" >&2
  fi
  printf '\r' >&2
  _dd_tui_drawn=0
}

# Dibuja _dd_tui_frame (array global) reemplazando el marco anterior.
_dd_tui_draw_frame() {
  local line
  _dd_tui_clear_frame
  for line in "${_dd_tui_frame[@]}"; do
    printf '%s\n' "$line" >&2
  done
  _dd_tui_drawn=${#_dd_tui_frame[@]}
}

# Cantidad de opciones que caben en pantalla dejando título, ayuda y mensaje.
_dd_tui_list_rows() {
  local rows=""
  rows="$(stty size <&0 2>/dev/null | awk '{print $1}' || true)"
  if [[ ! "$rows" =~ ^[0-9]+$ ]]; then
    rows="${LINES:-24}"
  fi
  if [[ ! "$rows" =~ ^[0-9]+$ ]] || (( rows < 8 )); then
    rows=24
  fi
  printf '%s' "$((rows - 4))"
}

# Lee una tecla y deja el resultado en _dd_tui_key.
# Valores: UP DOWN ENTER SPACE ALL NONE CANCEL OTHER EOF.
_dd_tui_read_key() {
  local c rest
  _dd_tui_key=""
  if ! IFS= read -rsn1 c; then
    _dd_tui_key="EOF"
    return 0
  fi
  case "$c" in
    $'\033')
      # ESC puede ser cancelación o el prefijo de una flecha.
      rest=""
      if IFS= read -rsn2 -t 0.05 rest; then
        case "$rest" in
          '[A') _dd_tui_key="UP" ;;
          '[B') _dd_tui_key="DOWN" ;;
          *) _dd_tui_key="OTHER" ;;
        esac
      else
        _dd_tui_key="CANCEL"
      fi
      ;;
    ''|$'\n'|$'\r')
      # Enter: `read -n1` devuelve vacío porque el salto de línea es delimitador.
      _dd_tui_key="ENTER"
      ;;
    ' ')
      _dd_tui_key="SPACE"
      ;;
    k|K)
      _dd_tui_key="UP"
      ;;
    j|J)
      _dd_tui_key="DOWN"
      ;;
    a|A)
      _dd_tui_key="ALL"
      ;;
    n|N)
      _dd_tui_key="NONE"
      ;;
    q|Q)
      _dd_tui_key="CANCEL"
      ;;
    *)
      _dd_tui_key="OTHER"
      ;;
  esac
}

# ---------------------------------------------------------------------------
# Menús
# ---------------------------------------------------------------------------

# Selección múltiple. Todas las opciones empiezan marcadas.
# Imprime por stdout las elegidas, una por línea.
dd_tui_select_multi() {
  if ! dd_tui_available; then
    printf 'tui.sh: dd_tui_select_multi necesita una terminal interactiva\n' >&2
    return 2
  fi
  ( _dd_tui_select_multi_impl "$@" )
}

_dd_tui_select_multi_impl() {
  local title="${1:-Seleccionar}"
  if (( $# > 0 )); then
    shift
  fi
  local -a opts=("$@")
  local n=${#opts[@]}
  local -a sel=()
  local idx active=0 any mark pointer message=""
  local list_rows title_line start end

  if (( n == 0 )); then
    printf 'tui.sh: dd_tui_select_multi necesita al menos una opción\n' >&2
    return 1
  fi
  for (( idx=0; idx<n; idx++ )); do
    sel[idx]=1
  done

  list_rows="$(_dd_tui_list_rows)"
  (( list_rows < 3 )) && list_rows=3
  (( list_rows > n )) && list_rows=n

  _dd_tui_prepare_term

  while :; do
    start=0
    if (( active >= list_rows )); then
      start=$((active - list_rows + 1))
    fi
    end=$((start + list_rows))
    if (( end > n )); then
      end=$n
      start=$((n - list_rows))
      (( start < 0 )) && start=0
    fi
    title_line="$title"
    if (( list_rows < n )); then
      title_line+="  [$((start + 1))-$end de $n]"
    fi
    _dd_tui_frame=("$title_line")
    for (( idx=start; idx<end; idx++ )); do
      if (( sel[idx] )); then
        mark="[x]"
      else
        mark="[ ]"
      fi
      if (( idx == active )); then
        pointer=">"
      else
        pointer=" "
      fi
      _dd_tui_frame+=("${pointer} ${mark} ${opts[idx]}")
    done
    _dd_tui_frame+=("↑/↓ mover · espacio marcar · a todas · n ninguna · Enter confirmar · q cancelar")
    if [[ -n "$message" ]]; then
      _dd_tui_frame+=("$message")
    fi
    _dd_tui_draw_frame
    _dd_tui_read_key
    message=""

    case "$_dd_tui_key" in
      UP)
        active=$(( (active - 1 + n) % n ))
        ;;
      DOWN)
        active=$(( (active + 1) % n ))
        ;;
      SPACE)
        if (( sel[active] )); then
          sel[active]=0
        else
          sel[active]=1
        fi
        ;;
      ALL)
        for (( idx=0; idx<n; idx++ )); do
          sel[idx]=1
        done
        ;;
      NONE)
        for (( idx=0; idx<n; idx++ )); do
          sel[idx]=0
        done
        ;;
      ENTER)
        any=0
        for (( idx=0; idx<n; idx++ )); do
          if (( sel[idx] )); then
            any=1
            break
          fi
        done
        if (( any )); then
          break
        fi
        message="No hay ninguna opción marcada."
        ;;
      CANCEL|EOF)
        _dd_tui_teardown
        return 3
        ;;
      *)
        : ;;
    esac
  done

  _dd_tui_teardown
  for (( idx=0; idx<n; idx++ )); do
    if (( sel[idx] )); then
      printf '%s\n' "${opts[idx]}"
    fi
  done
  return 0
}

# Selección simple. Imprime por stdout la opción confirmada.
dd_tui_select_one() {
  if ! dd_tui_available; then
    printf 'tui.sh: dd_tui_select_one necesita una terminal interactiva\n' >&2
    return 2
  fi
  ( _dd_tui_select_one_impl "$@" )
}

_dd_tui_select_one_impl() {
  local title="${1:-Seleccionar}"
  if (( $# > 0 )); then
    shift
  fi
  local -a opts=("$@")
  local n=${#opts[@]}
  local idx active=0 pointer
  local list_rows title_line start end

  if (( n == 0 )); then
    printf 'tui.sh: dd_tui_select_one necesita al menos una opción\n' >&2
    return 1
  fi

  list_rows="$(_dd_tui_list_rows)"
  (( list_rows < 3 )) && list_rows=3
  (( list_rows > n )) && list_rows=n

  _dd_tui_prepare_term

  while :; do
    start=0
    if (( active >= list_rows )); then
      start=$((active - list_rows + 1))
    fi
    end=$((start + list_rows))
    if (( end > n )); then
      end=$n
      start=$((n - list_rows))
      (( start < 0 )) && start=0
    fi
    title_line="$title"
    if (( list_rows < n )); then
      title_line+="  [$((start + 1))-$end de $n]"
    fi
    _dd_tui_frame=("$title_line")
    for (( idx=start; idx<end; idx++ )); do
      if (( idx == active )); then
        pointer=">"
      else
        pointer=" "
      fi
      _dd_tui_frame+=("${pointer} ${opts[idx]}")
    done
    _dd_tui_frame+=("↑/↓ mover · Enter confirmar · q cancelar")
    _dd_tui_draw_frame
    _dd_tui_read_key

    case "$_dd_tui_key" in
      UP)
        active=$(( (active - 1 + n) % n ))
        ;;
      DOWN)
        active=$(( (active + 1) % n ))
        ;;
      ENTER)
        break
        ;;
      CANCEL|EOF)
        _dd_tui_teardown
        return 3
        ;;
      *)
        : ;;
    esac
  done

  _dd_tui_teardown
  printf '%s\n' "${opts[active]}"
  return 0
}

# ---------------------------------------------------------------------------
# SSH
# ---------------------------------------------------------------------------

# Emite un bloque ya parseado, deduplicando aliases en el array asociativo
# cuyo nombre se pasa como $5. $1 es el nombre del array de aliases.
_dd_ssh_flush_block() {
  local -n _dd_ssh_names_ref=$1
  local -n _dd_ssh_seen_ref=$5
  local alias_name

  for alias_name in "${_dd_ssh_names_ref[@]}"; do
    if [[ -n "${_dd_ssh_seen_ref[$alias_name]:-}" ]]; then
      continue
    fi
    _dd_ssh_seen_ref[$alias_name]=1
    printf '%s\t%s\t%s\t%s\n' "$alias_name" "${2:-}" "${3:-}" "${4:-}"
  done
}

# Expande las directivas Include de un config SSH a stdout, recursivamente.
# Respeta ~ y rutas relativas a ~/.ssh, y expande globs. Profundidad acotada
# para no colgarse con includes circulares.
_dd_ssh_expand() {
  local file="$1" depth="${2:-0}" line trimmed keyword rest inc
  local home="${HOME:-}"

  if (( depth > 10 )) || [[ ! -f "$file" ]]; then
    return 0
  fi

  while IFS= read -r line || [[ -n "$line" ]]; do
    line="${line%$'\r'}"
    trimmed="${line#"${line%%[![:space:]]*}"}"
    keyword="${trimmed%%[[:space:]]*}"
    rest="${trimmed#"$keyword"}"
    rest="${rest#${rest%%[![:space:]]*}}"

    if [[ "${keyword,,}" == "include" ]]; then
      rest="${rest%%#*}"
      rest="${rest%"${rest##*[![:space:]]}"}"
      [[ -n "$rest" ]] || continue
      case "$rest" in
        "~/"*) [[ -n "$home" ]] && rest="${home}/${rest#\~/}" || continue ;;
        "~") [[ -n "$home" ]] && rest="$home" || continue ;;
        /*) ;;
        *)
          [[ -n "$home" ]] || continue
          rest="${home}/.ssh/${rest}"
          ;;
      esac
      while IFS= read -r inc; do
        if [[ -n "$inc" && -f "$inc" ]]; then
          _dd_ssh_expand "$inc" $((depth + 1))
        fi
      done < <(compgen -G "$rest" || true)
    else
      printf '%s\n' "$line"
    fi
  done < "$file"
}

# Lista alias, user, hostname y port (TSV) de los bloques Host del config SSH.
# Ignora comodines (`*`, `?`, `!`) y `Host *`; deduplica por orden de aparición.
dd_ssh_hosts() {
  local cfg="${1:-}"
  if [[ -z "$cfg" ]]; then
    if [[ -z "${HOME:-}" ]]; then
      return 0
    fi
    cfg="${HOME}/.ssh/config"
  fi
  if [[ ! -f "$cfg" ]]; then
    return 0
  fi

  local -a names=()
  local -a words=()
  local -A seen=()
  local line trimmed keyword rest value name
  local user="" hostname="" port=""
  local in_block=0

  while IFS= read -r line || [[ -n "$line" ]]; do
    line="${line%$'\r'}"
    trimmed="${line#"${line%%[![:space:]]*}"}"
    if [[ -z "$trimmed" || "$trimmed" == '#'* ]]; then
      continue
    fi

    keyword="${trimmed%%[[:space:]]*}"
    rest="${trimmed#"$keyword"}"
    rest="${rest#"${rest%%[![:space:]]*}"}"
    rest="${rest%%#*}"
    keyword="${keyword,,}"

    case "$keyword" in
      host)
        if (( in_block )); then
          _dd_ssh_flush_block names "$user" "$hostname" "$port" seen
        fi
        names=()
        user=""
        hostname=""
        port=""
        in_block=1
        words=()
        if [[ -n "$rest" ]]; then
          IFS=$' \t' read -r -a words <<<"$rest"
        fi
        for name in "${words[@]}"; do
          case "$name" in
            *'*'*|*'?'*|*'!'*)
              continue
              ;;
          esac
          names+=("$name")
        done
        ;;
      hostname|user|port)
        if (( in_block )); then
          value="${rest%%[[:space:]]*}"
          case "$keyword" in
            hostname) hostname="$value" ;;
            user) user="$value" ;;
            port) port="$value" ;;
          esac
        fi
        ;;
      match)
        if (( in_block )); then
          _dd_ssh_flush_block names "$user" "$hostname" "$port" seen
        fi
        names=()
        user=""
        hostname=""
        port=""
        in_block=0
        ;;
      *)
        : ;;
    esac
  done < <(_dd_ssh_expand "$cfg" 0)

  if (( in_block )); then
    _dd_ssh_flush_block names "$user" "$hostname" "$port" seen
  fi
  return 0
}
