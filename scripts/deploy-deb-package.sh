#!/usr/bin/env bash
#
# deploy-deb-package.sh — elige el equipo destino y delega la copia e
# instalación del .deb más nuevo en scripts/copy_and_install_in_raspi.sh.
#
# Con terminal interactiva y sin --host/RASPI_HOST muestra un menú con los
# hosts literales de ~/.ssh/config (alias, usuario, hostname y puerto) más la
# opción "Otro (host o IP)". Sin terminal no se queda esperando: exige destino.
#
# Uso:
#   ./scripts/deploy-deb-package.sh
#   ./scripts/deploy-deb-package.sh --host faci@faci-pi-zero.local
#   ./scripts/deploy-deb-package.sh --host=faci@faci-pi-zero.local --force
#   RASPI_HOST=faci@faci-pi-zero.local ./scripts/deploy-deb-package.sh
#
# Variables:
#   RASPI_HOST  usuario@host destino; si está definida, salta el menú. Acepta
#               un alias de ~/.ssh/config.
#   DEB_DIR     directorio de los .deb (por defecto <repo>/dist).
#   FORCE       si vale 1, reinstala aunque el hash coincida (por defecto 0);
#               equivale a --force.
#
# Opciones:
#   -h, --help          muestra esta ayuda.
#       --host HOST     destino usuario@host; salta el menú.
#       --force         equivale a FORCE=1.
#
# La detección de arquitectura, la elección del .deb, el scp y la instalación
# viven en scripts/copy_and_install_in_raspi.sh; este script solo resuelve el
# destino y le pasa el control con exec (misma salida, mismo código de salida).
#
# Ejemplos:
#   ./scripts/deploy-deb-package.sh
#   FORCE=1 ./scripts/deploy-deb-package.sh --host pi
#   DEB_DIR=/tmp/debs RASPI_HOST=faci@192.168.1.50 ./scripts/deploy-deb-package.sh
#
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd -- "${SCRIPT_DIR}/.." && pwd)"
# shellcheck source=lib/tui.sh
source "${SCRIPT_DIR}/lib/tui.sh"

DEB_DIR="${DEB_DIR:-${REPO_ROOT}/dist}"
FORCE="${FORCE:-0}"

usage() {
  cat <<'EOF'
Uso: scripts/deploy-deb-package.sh [Opciones]

Elige el equipo destino y delega la copia e instalación del .deb más nuevo
para la arquitectura remota en scripts/copy_and_install_in_raspi.sh.

Opciones:
  -h, --help          Muestra esta ayuda y sale.
      --host HOST     Destino usuario@host (acepta alias de ~/.ssh/config).
                      También se acepta --host=usuario@host. Salta el menú.
      --force         Reinstala aunque el hash coincida (FORCE=1).

Variables:
  RASPI_HOST  usuario@host. Si está definida, salta el menú.
  DEB_DIR     Directorio de los .deb (por defecto <repo>/dist).
  FORCE       1 = reinstalar aunque el hash coincida (por defecto 0).

Sin --host ni RASPI_HOST, y con terminal interactiva, se muestra un menú con
los hosts de ~/.ssh/config y la opción "Otro (host o IP)". Sin terminal y sin
destino el script falla en lugar de esperar.

Ejemplos:
  ./scripts/deploy-deb-package.sh
  ./scripts/deploy-deb-package.sh --host faci@faci-pi-zero.local
  ./scripts/deploy-deb-package.sh --host=faci@faci-pi-zero.local --force
  RASPI_HOST=faci@faci-pi-zero.local ./scripts/deploy-deb-package.sh
  DEB_DIR=dist FORCE=1 ./scripts/deploy-deb-package.sh --host pi
EOF
}

# ---------------------------------------------------------------------------
# Argumentos
# ---------------------------------------------------------------------------

CLI_HOST=""
HOST_GIVEN=0
while (( $# > 0 )); do
  case "$1" in
    -h | --help)
      usage
      exit 0
      ;;
    --host)
      if (( $# < 2 )); then
        echo "✗ --host necesita un destino usuario@host" >&2
        usage >&2
        exit 2
      fi
      CLI_HOST="$2"
      HOST_GIVEN=1
      shift
      ;;
    --host=*)
      CLI_HOST="${1#--host=}"
      HOST_GIVEN=1
      ;;
    --force)
      FORCE=1
      ;;
    *)
      echo "✗ argumento inesperado: $1" >&2
      usage >&2
      exit 2
      ;;
  esac
  shift
done

if (( HOST_GIVEN )) && [[ -z "${CLI_HOST//[[:space:]]/}" || "$CLI_HOST" =~ [[:space:]] ]]; then
  echo "✗ destino inválido: '${CLI_HOST}'" >&2
  exit 2
fi

# ---------------------------------------------------------------------------
# Resolución del destino
# ---------------------------------------------------------------------------

TARGET=""
if [[ -n "$CLI_HOST" ]]; then
  TARGET="$CLI_HOST"
elif [[ -n "${RASPI_HOST:-}" ]]; then
  TARGET="$RASPI_HOST"
fi

if [[ -z "$TARGET" ]]; then
  if ! dd_tui_available; then
    echo "✗ no hay destino ni terminal interactiva para elegirlo" >&2
    echo "  Pasá --host usuario@host o definí RASPI_HOST." >&2
    usage >&2
    exit 2
  fi

  # Una opción por host literal de ~/.ssh/config, con la metadata disponible:
  # `alias  usuario@host:puerto` (se omiten las partes vacías).
  opts=()
  while IFS=$'\t' read -r alias_name ssh_user ssh_host ssh_port; do
    [[ -n "$alias_name" ]] || continue
    meta=""
    if [[ -n "$ssh_host" ]]; then
      if [[ -n "$ssh_user" ]]; then
        meta="${ssh_user}@${ssh_host}"
      else
        meta="$ssh_host"
      fi
      if [[ -n "$ssh_port" ]]; then
        meta+=":${ssh_port}"
      fi
    fi
    if [[ -n "$meta" ]]; then
      opts+=("${alias_name}  ${meta}")
    else
      opts+=("$alias_name")
    fi
  done < <(dd_ssh_hosts)

  OTHER_LABEL="Otro (host o IP)"
  opts+=("$OTHER_LABEL")

  sel=""
  sel_rc=0
  sel="$(dd_tui_select_one "Destino del deploy" "${opts[@]}")" || sel_rc=$?

  if [[ -z "$sel" ]]; then
    if (( sel_rc == 2 )); then
      echo "✗ no hay terminal interactiva para el menú" >&2
      echo "  Pasá --host usuario@host o definí RASPI_HOST." >&2
      usage >&2
      exit 2
    fi
    echo "⚠ cancelado" >&2
    case "$sel_rc" in
      3 | 130 | 143) exit "$sel_rc" ;;
      *) exit 1 ;;
    esac
  fi

  if [[ "$sel" == "$OTHER_LABEL" ]]; then
    other=""
    read -r -p "Host o IP (usuario@host opcional): " other || other=""
    if [[ -z "$other" || "$other" =~ [[:space:]] ]]; then
      echo "✗ destino inválido: '${other}' (sin espacios y no vacío)" >&2
      exit 2
    fi
    if [[ "$other" != *@* ]]; then
      other_user=""
      default_user="${USER:-$(id -un 2>/dev/null || printf 'root')}"
      read -r -p "Usuario [${default_user}]: " other_user || other_user=""
      other_user="${other_user:-$default_user}"
      if [[ -z "$other_user" || "$other_user" =~ [[:space:]] ]]; then
        echo "✗ usuario inválido: '${other_user}' (sin espacios y no vacío)" >&2
        exit 2
      fi
      other="${other_user}@${other}"
    fi
    TARGET="$other"
  else
    # El alias es el primer token de la etiqueta y no puede tener espacios.
    TARGET="${sel%%[[:space:]]*}"
  fi
fi

if [[ -z "$TARGET" ]]; then
  echo "✗ no se pudo determinar el destino" >&2
  exit 2
fi

# ---------------------------------------------------------------------------
# Delegación
# ---------------------------------------------------------------------------

echo "→ destino: ${TARGET}"
echo "→ paquete: el más nuevo para la arquitectura remota en ${DEB_DIR}"

export DEB_DIR FORCE
exec "${SCRIPT_DIR}/copy_and_install_in_raspi.sh" "$TARGET"
