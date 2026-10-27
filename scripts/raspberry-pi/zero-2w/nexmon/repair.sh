#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
#
# repair.sh — recuperación de una instalación DKMS a medias en la Pi Zero 2 W.
#
# Pensado para cuando DKMS, dpkg o el build quedaron interrumpidos (corte de
# energía, reinicio durante la compilación, OOM). Limpia el estado DKMS y
# vuelve a instalar restringido al kernel actual con un solo job (lo hace
# install.sh), sin compilar para rpt-rpi-2712.
#
# Se relanza como unidad `dd-nexmon-repair-<timestamp>` SIN `--collect`, para
# que un fallo quede visible en el journal.
#
# Uso:
#   sudo ./repair.sh
#   sudo ./repair.sh --nvram=kali --user=pi
#   sudo ./repair.sh --test     # tras reparar, lanza test.sh (reinicia)
#
# No reinicia por sí solo salvo con --test. Log: $DD_HOME/nexmon-repair.log.

set -Eeuo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib.sh
source "${SCRIPT_DIR}/lib.sh"

# El parser consume los argumentos con shift; guardarlos para el relanzamiento
# systemd (si no, --test/--nvram/--user se pierden).
ORIG_ARGS=("$@")

NVRAM_MODE="stock"
ARG_USER=""
RUN_TEST=0

usage() {
  cat <<'EOF'
Uso: repair.sh [opciones]

  --nvram=stock|kali  NVRAM 43436s a usar (por defecto stock).
  --user=NAME         Usuario dueño de capturas y logs.
  --test              Al terminar de reparar, lanza test.sh (instala autotest
                      y reinicia).
  -h, --help          Muestra esta ayuda.

Requiere root. Limpia el estado DKMS interrumpido y reinstala el driver solo
para el kernel actual, sin reiniciar (salvo con --test).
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
    --test)
      RUN_TEST=1
      shift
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

LOG="${DD_HOME}/nexmon-repair.log"

if [[ -z "${DD_REPAIR_UNDER_SYSTEMD:-}" ]]; then
  command -v systemd-run >/dev/null 2>&1 \
    || die "systemd-run no está disponible; ejecutá repair.sh como root fuera de systemd"

  # Precrear el log con dueño del usuario para poder seguirlo en vivo.
  touch "${LOG}" 2>/dev/null || true
  chown "${DD_USER}" "${LOG}" 2>/dev/null || true

  UNIT="dd-nexmon-repair-$(date +%Y%m%d-%H%M%S)"
  # Sin --collect: si falla, la unidad queda para inspeccionar el journal.
  # --no-block: volvemos enseguida para imprimir el nombre y las instrucciones.
  systemd-run \
    --unit="${UNIT}" \
    --no-block \
    --property=Type=oneshot \
    --property=TimeoutStartSec=60min \
    --property=StandardOutput=journal \
    --property=StandardError=journal \
    --setenv=DD_REPAIR_UNDER_SYSTEMD=1 \
    bash "${SCRIPT_DIR}/repair.sh" "${ORIG_ARGS[@]}"

  cat <<EOF

Lanzado: ${UNIT}

Seguí el progreso (puede tardar 10–20 min por la compilación):
  journalctl -u ${UNIT} -f
  tail -f ${DD_HOME}/nexmon-repair.log

Al terminar queda el driver/firmware listo. No reinicia salvo que hayas pasado
--test; en ese caso se encadena test.sh y la Pi se reinicia sola.
EOF
  exit 0
fi

mkdir -p "${DD_HOME}" 2>/dev/null || true
[[ -d "${DD_HOME}" ]] || die "no existe el home del usuario ${DD_USER}: ${DD_HOME}"

exec > >(tee -a "${LOG}") 2>&1
trap 'chown "${DD_USER}" "${LOG}" 2>/dev/null || true' EXIT

say "Reparación Nexmon ($(date -Is))"
echo "Kernel:  $(uname -r)"
echo "Usuario: ${DD_USER} (${DD_HOME})"

KERNEL="$(uname -r)"
[[ -d "/lib/modules/${KERNEL}/build" ]] \
  || die "faltan los headers de ${KERNEL}; instalá linux-headers-${KERNEL}"

say "Deteniendo autotest y rollback"
systemctl disable --now dd-nexmon-autotest.service >/dev/null 2>&1 || true
systemctl disable --now dd-nexmon-rollback.timer >/dev/null 2>&1 || true
rm -f /root/dd-nexmon-autotest.done "${DD_HOME}/nexmon-autotest.result"
if [[ -f "${DD_HOME}/nexmon-autotest.log" ]]; then
  mv -f "${DD_HOME}/nexmon-autotest.log" "${DD_HOME}/nexmon-autotest.log.prev"
  chown "${DD_USER}" "${DD_HOME}/nexmon-autotest.log.prev" 2>/dev/null || true
fi

say "Limpiando estado DKMS anterior"
dkms remove -m brcmfmac-nexmon -v 6.18.39.3 --all >/dev/null 2>&1 || true
rm -rf /var/lib/dkms/brcmfmac-nexmon/6.18.39.3

if [[ -n "$(dpkg --audit 2>/dev/null || true)" ]]; then
  warn "dpkg tiene paquetes a medio configurar; se intenta limpiar el driver"
  dpkg --audit || true
  export DEBIAN_FRONTEND=noninteractive
  dpkg --remove --force-remove-reinstreq brcmfmac-nexmon-dkms >/dev/null 2>&1 \
    || warn "no se pudo quitar brcmfmac-nexmon-dkms; install.sh intentará repararlo"
fi

say "Reinstalando driver y firmware (solo ${KERNEL}, sin reiniciar)"
INSTALL_ARGS=(--no-reboot --nvram="${NVRAM_MODE}")
if [[ -n "${ARG_USER}" ]]; then
  INSTALL_ARGS+=(--user="${ARG_USER}")
fi
bash "${SCRIPT_DIR}/install.sh" "${INSTALL_ARGS[@]}"

if [[ ${RUN_TEST} -eq 1 ]]; then
  say "Reparación terminada; lanzando test.sh"
  TEST_ARGS=(--nvram="${NVRAM_MODE}")
  if [[ -n "${ARG_USER}" ]]; then
    TEST_ARGS+=(--user="${ARG_USER}")
  fi
  bash "${SCRIPT_DIR}/test.sh" "${TEST_ARGS[@]}"
  info "test.sh quedó lanzado como unidad independiente; esta reparación no reinicia."
else
  say "Reparación terminada"
  cat <<EOF

El sistema quedó listo para el próximo arranque. No se reinició.

Para verificar ahora sin reiniciar:
  sudo /usr/local/sbin/dd-nexmon-verify

Para probar la instalación completa (reinicia):
  sudo ${SCRIPT_DIR}/test.sh --nvram=${NVRAM_MODE}
EOF
fi
