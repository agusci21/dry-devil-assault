#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
#
# test.sh — prueba autónoma del modo monitor de Nexmon en la Pi Zero 2 W.
#
# Instala/verifica el driver y el firmware dentro de una unidad systemd
# transitoria, programa el autotest de arranque y reinicia. Al volver, el
# autotest captura 20 s, restaura NetworkManager y deja PASS/FAIL en el home
# del usuario configurado.
#
# Se relanza como unidad `dd-nexmon-test-<timestamp>` SIN `--collect`: así, si
# algo falla, la unidad y su journal quedan visibles para diagnosticar.
#
# Uso:
#   sudo ./test.sh
#   sudo ./test.sh --nvram=kali --user=pi
#
# Requiere root, Raspberry Pi Zero 2 W y conexión a internet la primera vez
# (para bajar los .deb). La compilación puede tardar 10–20 min.

set -Eeuo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib.sh
source "${SCRIPT_DIR}/lib.sh"

NVRAM_MODE="stock"
ARG_USER=""

usage() {
  cat <<'EOF'
Uso: test.sh [opciones]

  --nvram=stock|kali  NVRAM 43436s a usar (por defecto stock).
  --user=NAME         Usuario dueño de capturas y logs.
  -h, --help          Muestra esta ayuda.

Requiere root. El script se relanza como unidad systemd, instala el driver y
el firmware, programa el autotest de arranque y reinicia la Pi.
EOF
}

while [[ $# -gt 0 ]]; do
  case "${1}" in
    --nvram=stock|--nvram=kali)
      NVRAM_MODE="${1#--nvram=}"
      shift
      ;;
    --nvram)
      [[ $# -ge 2 ]] || die "--nvram requiere stock o kali"
      NVRAM_MODE="${2}"
      shift 2
      ;;
    --user=*)
      ARG_USER="${1#--user=}"
      [[ -n "${ARG_USER}" ]] || die "--user requiere un nombre"
      shift
      ;;
    --user)
      [[ $# -ge 2 && -n "${2}" ]] || die "--user requiere un nombre"
      ARG_USER="${2}"
      shift 2
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      usage >&2
      die "opción desconocida: ${1}"
      ;;
  esac
done

case "${NVRAM_MODE}" in
  stock|kali) ;;
  *) die "valor de --nvram no válido: ${NVRAM_MODE} (usá stock o kali)" ;;
esac

require_root

if [[ -n "${ARG_USER}" ]]; then
  DD_USER="${ARG_USER}"
  DD_CAPTURE_DIR=""
  detect_user
  id -u "${DD_USER}" >/dev/null 2>&1 \
    || die "no existe el usuario ${DD_USER}; pasá --user=NAME con un usuario real"
fi

# Relanzamiento: la compilación/instalación no debe depender de la sesión SSH.
if [[ -z "${DD_TEST_UNDER_SYSTEMD:-}" ]]; then
  command -v systemd-run >/dev/null 2>&1 \
    || die "systemd-run no está disponible; ejecutá ssh-autotest.sh a mano"

  UNIT="dd-nexmon-test-$(date +%Y%m%d-%H%M%S)"
  RUN_ARGS=(--nvram="${NVRAM_MODE}")
  if [[ -n "${ARG_USER}" ]]; then
    RUN_ARGS+=(--user="${ARG_USER}")
  fi

  # Sin --collect: si falla, la unidad queda para leer el journal.
  # --no-block: volvemos enseguida para imprimir el nombre y las instrucciones.
  systemd-run \
    --unit="${UNIT}" \
    --no-block \
    --property=Type=oneshot \
    --property=TimeoutStartSec=60min \
    --property=StandardOutput=journal \
    --property=StandardError=journal \
    --setenv=DD_TEST_UNDER_SYSTEMD=1 \
    bash "${SCRIPT_DIR}/test.sh" "${RUN_ARGS[@]}"

  cat <<EOF

Lanzado: ${UNIT}

Seguí el progreso (la instalación puede tardar 10–20 min):
  journalctl -u ${UNIT} -f

SSH se va a cortar cuando la Pi reinicie. Esperá 2–4 minutos y volvé a entrar.
Después leé el resultado:
  cat ${DD_HOME}/nexmon-autotest.result
  cat ${DD_HOME}/nexmon-autotest.log

Si el WiFi no vuelve en 10–12 minutos, el rollback automático restaura el
driver y el firmware originales.
EOF
  exit 0
fi

say "Prueba autónoma Nexmon (${NVRAM_MODE})"
SSH_ARGS=(--nvram="${NVRAM_MODE}")
if [[ -n "${ARG_USER}" ]]; then
  SSH_ARGS+=(--user="${ARG_USER}")
fi
bash "${SCRIPT_DIR}/ssh-autotest.sh" "${SSH_ARGS[@]}"
