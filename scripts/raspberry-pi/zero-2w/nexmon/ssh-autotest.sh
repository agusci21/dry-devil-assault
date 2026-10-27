#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
#
# ssh-autotest.sh — prepara la prueba autónoma de Nexmon y reinicia.
#
# Qué hace:
#   1. Instala/verifica el driver y el firmware (install.sh --no-reboot).
#   2. Instala /usr/local/sbin/dd-nexmon-autotest y su unidad systemd, que se
#      ejecuta una sola vez en el próximo arranque.
#   3. Borra el resultado anterior y rota el log.
#   4. Reinicia. El autotest captura 20 s, restaura NetworkManager y deja
#      PASS/FAIL en $DD_HOME/nexmon-autotest.result.
#
# Uso:
#   sudo ./ssh-autotest.sh
#   sudo ./ssh-autotest.sh --nvram=kali --user=pi
#
# Si el WiFi no vuelve, el timer dd-nexmon-rollback.timer restaura driver y
# firmware a los 10 minutos del arranque.

set -Eeuo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib.sh
source "${SCRIPT_DIR}/lib.sh"

NVRAM_MODE="stock"
ARG_USER=""
INSTALL_ARGS=(--no-reboot)
UNIT_FILE="/etc/systemd/system/dd-nexmon-autotest.service"
DONE="/root/dd-nexmon-autotest.done"

usage() {
  cat <<'EOF'
Uso: ssh-autotest.sh [opciones]

  --nvram=stock|kali  NVRAM 43436s a usar (por defecto stock).
  --user=NAME         Usuario dueño de capturas y logs.
  -h, --help          Muestra esta ayuda.

Requiere root. Instala driver/firmware, programa el autotest de arranque y
reinicia la Raspberry Pi.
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

INSTALL_ARGS+=(--nvram="${NVRAM_MODE}")
if [[ -n "${ARG_USER}" ]]; then
  DD_USER="${ARG_USER}"
  DD_CAPTURE_DIR=""
  detect_user
  id -u "${DD_USER}" >/dev/null 2>&1 \
    || die "no existe el usuario ${DD_USER}; pasá --user=NAME con un usuario real"
  INSTALL_ARGS+=(--user="${ARG_USER}")
fi

say "Instalando/verificando driver y firmware"
bash "${SCRIPT_DIR}/install.sh" "${INSTALL_ARGS[@]}"

# install.sh acaba de escribir la configuración; releerla por si cambió el
# usuario o el directorio de capturas.
if [[ -r "${DD_CONFIG}" ]]; then
  # shellcheck disable=SC1090
  source "${DD_CONFIG}"
fi
DD_CAPTURE_DIR="${DD_CAPTURE_DIR:-${DD_HOME}/captures}"
[[ -d "${DD_HOME}" ]] || die "no existe el home del usuario ${DD_USER}: ${DD_HOME}"

say "Instalando autotest de arranque"
install -m 0755 "${SCRIPT_DIR}/autotest.sh" /usr/local/sbin/dd-nexmon-autotest

cat >"${UNIT_FILE}" <<'EOF'
[Unit]
Description=Autotest Nexmon monitor (una sola vez)
After=NetworkManager.service
Wants=NetworkManager.service
ConditionPathExists=!/root/dd-nexmon-autotest.done

[Service]
Type=oneshot
ExecStart=/usr/local/sbin/dd-nexmon-autotest
TimeoutStartSec=8min
StandardOutput=journal
StandardError=journal

[Install]
WantedBy=multi-user.target
EOF

systemctl daemon-reload
systemctl enable dd-nexmon-autotest.service >/dev/null

rm -f "${DONE}" "${DD_HOME}/nexmon-autotest.result"
if [[ -f "${DD_HOME}/nexmon-autotest.log" ]]; then
  mv -f "${DD_HOME}/nexmon-autotest.log" "${DD_HOME}/nexmon-autotest.log.prev"
  chown "${DD_USER}" "${DD_HOME}/nexmon-autotest.log.prev" 2>/dev/null || true
fi

say "Listo para reiniciar"
cat <<EOF

El autotest va a hacer esto automáticamente:
  1. Esperar a que wlan0 esté conectado.
  2. Verificar driver/firmware y que la PHY anuncie * monitor.
  3. Poner la WiFi en monitor y capturar 20 s.
  4. Restaurar NetworkManager.
  5. Esperar a que vuelva wlan0 y que SSH esté activo.
  6. Escribir PASS/FAIL en:
       ${DD_HOME}/nexmon-autotest.result
       ${DD_HOME}/nexmon-autotest.log

SSH se va a cortar. Esperá 2–4 minutos y volvé a entrar por SSH.
Después leé:
  cat ${DD_HOME}/nexmon-autotest.result
  cat ${DD_HOME}/nexmon-autotest.log

Si el WiFi no vuelve, esperá hasta 10 minutos: el rollback automático
restaura el driver/firmware original y reinicia. El log queda guardado.

Reiniciando en 10 segundos...
EOF

sync
sleep 10
reboot
