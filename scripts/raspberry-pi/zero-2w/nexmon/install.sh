#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
#
# install.sh — instala el driver Nexmon y el firmware con modo monitor en la
# WiFi interna de una Raspberry Pi Zero 2 W (variante 43436s).
#
# Qué hace:
#   1. Valida modelo Zero 2 W, kernel actual y headers.
#   2. Descarga/verifica los .deb externos si faltan (fetch-deps.sh).
#   3. Repara dpkg a medias sin permitir compilaciones para rpt-rpi-2712.
#   4. Instala dependencias y el driver brcmfmac-nexmon 6.18.39.3 por DKMS.
#   5. Instala el firmware 43430 Nexmon con NVRAM 43436s y sin CLM.
#   6. Instala scripts de runtime, /etc/dd-nexmon.conf y el timer de rollback.
#
# Uso:
#   sudo ./install.sh [--nvram=stock|kali] [--no-reboot] [--user=NAME] [--deb-dir=DIR]
#
# Después del reinicio, verificá con /usr/local/sbin/dd-nexmon-verify. Si el
# WiFi/SSH no vuelve, el timer restaura driver y firmware a los 10 minutos.

set -Eeuo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib.sh
source "${SCRIPT_DIR}/lib.sh"
# shellcheck source=driver.sh
source "${SCRIPT_DIR}/driver.sh"

KERNEL="$(uname -r)"
FW_DIR="/lib/firmware/brcm"
CURRENT="/root/dd-nexmon-backup-current"
STAMP="$(date +%Y%m%d-%H%M%S)"
BACKUP=""

DRIVER_DEB_NAME="brcmfmac-nexmon-dkms_6.18.39.3_all.deb"
DRIVER_SHA="3907d99f3b274db80db66c1b1377fac3590fa87c1aeb62620c9079da1e1e9b33"
FIRMWARE_DEB_NAME="firmware-nexmon_0.2_all.deb"
FIRMWARE_SHA="2e0b25cd01df3df877cbf614aaa111c431fc5f0d49ee708e4b99d727dadf008e"

NVRAM_MODE="stock"
NO_REBOOT=0
DEB_DIR="${SCRIPT_DIR}/vendor"
ARG_USER=""

# Scripts de runtime que instala el paso 2 del toolkit.
RUNTIME_SCRIPTS=(
  "monitor.sh:dd-monitor"
  "monitor-launch.sh:dd-monitor-launch"
  "rollback.sh:dd-nexmon-rollback"
  "autotest.sh:dd-nexmon-autotest"
  "verify.sh:dd-nexmon-verify"
)

FW_BACKUP_FILES=(
  "${FW_DIR}/brcmfmac43430-sdio.raspberrypi,model-zero-2-w.bin"
  "${FW_DIR}/brcmfmac43430-sdio.raspberrypi,model-zero-2-w.txt"
  "${FW_DIR}/brcmfmac43430-sdio.raspberrypi,model-zero-2-w.clm_blob"
  "${FW_DIR}/brcmfmac43430-sdio.clm_blob"
  "${FW_DIR}/brcmfmac43436s-sdio.raspberrypi,model-zero-2-w.bin"
  "${FW_DIR}/brcmfmac43436s-sdio.raspberrypi,model-zero-2-w.txt"
  "${FW_DIR}/brcmfmac43436s-sdio.raspberrypi,model-zero-2-w.clm_blob"
  "${FW_DIR}/brcmfmac43436s-sdio.clm_blob"
)

usage() {
  cat <<'EOF'
Uso: install.sh [opciones]

  --nvram=stock|kali  NVRAM 43436s a usar (por defecto stock).
  --no-reboot         No reinicia al terminar.
  --user=NAME         Usuario dueño de capturas y logs (default: SUDO_USER).
  --deb-dir=DIR       Directorio con los .deb (default: vendor/).
  -h, --help          Muestra esta ayuda.

Requiere root, Raspberry Pi Zero 2 W, Raspberry Pi OS 64-bit Debian 13,
headers del kernel actual e internet la primera vez.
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
    --no-reboot)
      NO_REBOOT=1
      shift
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
    --deb-dir=*)
      DEB_DIR="${1#--deb-dir=}"
      [[ -n "${DEB_DIR}" ]] || die "--deb-dir requiere un directorio"
      shift
      ;;
    --deb-dir)
      [[ $# -ge 2 && -n "${2}" ]] || die "--deb-dir requiere un directorio"
      DEB_DIR="${2}"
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
fi

id -u "${DD_USER}" >/dev/null 2>&1 \
  || die "no existe el usuario ${DD_USER}; pasá --user=NAME con un usuario real"

DRIVER_DEB="${DEB_DIR}/${DRIVER_DEB_NAME}"
FIRMWARE_DEB="${DEB_DIR}/${FIRMWARE_DEB_NAME}"

say "Validando sistema"
MODEL="$(tr '\0' ' ' </proc/device-tree/model 2>/dev/null || true)"
MODEL="${MODEL% }"
[[ -n "${MODEL}" ]] || die "no se pudo leer /proc/device-tree/model; ¿esto es una Raspberry Pi?"
[[ "${MODEL}" == *"Zero 2"* ]] \
  || die "modelo no soportado (${MODEL}); este toolkit es para Raspberry Pi Zero 2 W"
info "Modelo: ${MODEL}"
info "Kernel: ${KERNEL}"
info "Usuario: ${DD_USER} (${DD_HOME})"

[[ "${KERNEL}" != *"rpt-rpi-2712"* ]] \
  || die "este toolkit no compila para ${KERNEL} (Pi 5); ejecutalo en la Zero 2 W"
if [[ ! -d "/lib/modules/${KERNEL}/build" ]] \
   || [[ ! -f "/lib/modules/${KERNEL}/build/Makefile" ]]; then
  info "Faltan los headers de ${KERNEL}; se instalarán con las dependencias"
fi

for entry in "${RUNTIME_SCRIPTS[@]}"; do
  [[ -f "${SCRIPT_DIR}/${entry%%:*}" ]] \
    || die "falta ${SCRIPT_DIR}/${entry%%:*}; el toolkit está incompleto (scripts de runtime)"
done

sha_ok() {
  local file="$1"
  local expected="$2"
  [[ -f "${file}" ]] || return 1
  [[ "$(sha256sum "${file}" | awk '{print $1}')" == "${expected}" ]]
}

ensure_debs() {
  if ! sha_ok "${DRIVER_DEB}" "${DRIVER_SHA}" \
     || ! sha_ok "${FIRMWARE_DEB}" "${FIRMWARE_SHA}"; then
    say "Obteniendo dependencias en ${DEB_DIR}"
    bash "${SCRIPT_DIR}/fetch-deps.sh" --dest "${DEB_DIR}"
  else
    info "Dependencias locales verificadas en ${DEB_DIR}"
  fi

  sha_ok "${DRIVER_DEB}" "${DRIVER_SHA}" \
    || die "el SHA256 del driver no coincide: ${DRIVER_DEB}"
  sha_ok "${FIRMWARE_DEB}" "${FIRMWARE_SHA}" \
    || die "el SHA256 del firmware no coincide: ${FIRMWARE_DEB}"
}

# Si una instalación anterior quedó a medias, parchear las fuentes ANTES de
# dpkg --configure -a para que no compile para rpt-rpi-2712.
repair_dpkg() {
  local audit
  audit="$(dpkg --audit 2>/dev/null || true)"
  [[ -z "${audit}" ]] && return 0

  say "Paquetes a medio configurar; reparando antes de continuar"
  printf '%s\n' "${audit}"

  if [[ -f "${DD_DRIVER_SRC}/dkms.conf" ]]; then
    info "Restringiendo ${DD_DRIVER_SRC} al kernel actual antes del configure"
    _dd_driver_patch_sources "${KERNEL}"
  elif [[ -f "${DRIVER_DEB}" ]]; then
    info "Extrayendo las fuentes del driver para parchearlas antes del configure"
    _dd_driver_extract_source "${DRIVER_DEB}"
    _dd_driver_patch_sources "${KERNEL}"
  else
    warn "No hay fuentes del driver para parchear; dpkg podría compilar para otro kernel"
  fi

  # El estado viejo de DKMS puede conservar un dkms.conf sin el
  # BUILD_EXCLUSIVE_KERNEL. Se limpia para que el configure use las fuentes
  # recién parcheadas y no compile para rpt-rpi-2712.
  if [[ -d "/var/lib/dkms/${DD_DRIVER_MODULE}/${DD_DRIVER_VERSION}" ]]; then
    info "Limpiando el estado DKMS anterior antes del configure"
    dkms remove -m "${DD_DRIVER_MODULE}" -v "${DD_DRIVER_VERSION}" --all \
      >/dev/null 2>&1 || true
    rm -rf "/var/lib/dkms/${DD_DRIVER_MODULE}/${DD_DRIVER_VERSION}"
  fi

  export DEBIAN_FRONTEND=noninteractive
  warn "La reparación puede compilar el driver para ${KERNEL}; puede tardar 10–20 min"
  dpkg --configure -a || apt-get -f install -y || true
  if [[ -n "$(dpkg --audit 2>/dev/null || true)" ]]; then
    dpkg --audit || true
    die "dpkg sigue con paquetes a medio configurar; revisá 'dpkg --audit' y 'apt-get -f install'"
  fi
}

install_dependencies() {
  local pkgs=(
    dkms kmod iw rfkill net-tools wireless-tools ethtool aircrack-ng tcpdump
  )

  say "Instalando dependencias del sistema"
  export DEBIAN_FRONTEND=noninteractive
  apt-get update || warn "apt-get update falló; se intenta con el índice local"
  if [[ ! -d "/lib/modules/${KERNEL}/build" ]]; then
    pkgs+=("linux-headers-${KERNEL}")
  fi
  apt-get install -y "${pkgs[@]}"
  [[ -d "/lib/modules/${KERNEL}/build" ]] \
    || die "no quedaron los headers de ${KERNEL}; instalá linux-headers-${KERNEL} y reintentá"
}

backup_firmware() {
  local existing f b

  existing="$(cat "${CURRENT}" 2>/dev/null || true)"
  if [[ -n "${existing}" && -d "${existing}/firmware" ]] \
     && [[ -n "$(find "${existing}/firmware" -mindepth 1 -maxdepth 1 -print -quit 2>/dev/null)" ]]; then
    BACKUP="${existing}"
    info "Reutilizando backup existente: ${BACKUP}"
  else
    BACKUP="/root/nexmon-backup-${STAMP}"
    info "Creando backup nuevo en ${BACKUP}"
  fi

  mkdir -p "${BACKUP}/firmware"
  printf '%s\n' "${BACKUP}" >"${CURRENT}"

  if [[ ! -e "${BACKUP}/dkms-status.txt" ]]; then
    dkms status >"${BACKUP}/dkms-status.txt" 2>&1 || true
  fi
  if [[ ! -e "${BACKUP}/package.txt" ]]; then
    dpkg-query -W -f='${Package} ${Version}\n${Status}\n' "${DD_DRIVER_PACKAGE}" \
      >"${BACKUP}/package.txt" 2>&1 || true
  fi

  # Copiar solo lo que falte, para completar también un backup viejo.
  for f in "${FW_BACKUP_FILES[@]}"; do
    b="${BACKUP}/firmware/$(basename -- "${f}")"
    if [[ ! -e "${b}" && ! -L "${b}" ]] && { [[ -e "${f}" ]] || [[ -L "${f}" ]]; }; then
      cp -a "${f}" "${b}"
      if [[ -L "${f}" ]]; then
        readlink "${f}" >"${b}.target" 2>/dev/null || true
      fi
    fi
  done

  info "Backup de firmware: ${BACKUP}"
}

install_firmware() {
  local tmp bin_src nvram_src target

  tmp="$(mktemp -d)"
  if ! dpkg-deb -x "${FIRMWARE_DEB}" "${tmp}"; then
    rm -rf "${tmp}"
    die "no se pudo extraer ${FIRMWARE_DEB}"
  fi

  bin_src="${tmp}/usr/lib/firmware/cypress/cyfmac43430-sdio.bin"
  nvram_src="${tmp}/usr/lib/firmware/brcm/brcmfmac43436s-sdio.txt"
  if [[ ! -f "${bin_src}" || ! -f "${nvram_src}" ]]; then
    rm -rf "${tmp}"
    die "el paquete de firmware no trae cyfmac43430-sdio.bin o brcmfmac43436s-sdio.txt"
  fi

  install -d -m 0755 "${FW_DIR}"
  install -m 0644 "${bin_src}" "${FW_DIR}/brcmfmac43436s-sdio.nexmon.bin"
  install -m 0644 "${nvram_src}" "${FW_DIR}/brcmfmac43436s-sdio.nexmon-kali.txt"

  if [[ -f "${FW_DIR}/brcmfmac43436s-sdio.txt" ]]; then
    install -m 0644 "${FW_DIR}/brcmfmac43436s-sdio.txt" \
      "${FW_DIR}/brcmfmac43436s-sdio.nexmon-stock.txt"
  else
    install -m 0644 "${nvram_src}" "${FW_DIR}/brcmfmac43436s-sdio.nexmon-stock.txt"
  fi
  rm -rf "${tmp}"

  # La combinación probada es firmware 43430 + NVRAM 43436s SIN CLM. Se borran
  # los symlinks de CLM model-specific y el genérico; el backup los conserva.
  rm -f \
    "${FW_DIR}/brcmfmac43430-sdio.raspberrypi,model-zero-2-w.clm_blob" \
    "${FW_DIR}/brcmfmac43436s-sdio.raspberrypi,model-zero-2-w.clm_blob" \
    "${FW_DIR}/brcmfmac43430-sdio.clm_blob" \
    "${FW_DIR}/brcmfmac43436s-sdio.clm_blob" \
    "${FW_DIR}/brcmfmac43436s-sdio.nexmon.clm_blob"

  for target in \
    "brcmfmac43430-sdio.raspberrypi,model-zero-2-w" \
    "brcmfmac43436s-sdio.raspberrypi,model-zero-2-w"; do
    ln -sfn "brcmfmac43436s-sdio.nexmon.bin" "${FW_DIR}/${target}.bin"
    ln -sfn "brcmfmac43436s-sdio.nexmon-${NVRAM_MODE}.txt" "${FW_DIR}/${target}.txt"
  done

  depmod -a "${KERNEL}"
  _dd_driver_verify_modinfo
  info "Firmware: 43430 Nexmon + NVRAM 43436s (${NVRAM_MODE}) sin CLM"
  warn "No uses NVRAM 43430 (boardtype=0x0726): crashea en la variante 43436s (boardtype=0x0727)"
}

install_runtime_scripts() {
  local entry src dst
  for entry in "${RUNTIME_SCRIPTS[@]}"; do
    src="${SCRIPT_DIR}/${entry%%:*}"
    dst="/usr/local/sbin/${entry##*:}"
    install -m 0755 "${src}" "${dst}"
    info "Instalado ${dst}"
  done
}

install_rollback_timer() {
  cat >/etc/systemd/system/dd-nexmon-rollback.service <<'EOF'
[Unit]
Description=Rollback de Nexmon si no se confirma

[Service]
Type=oneshot
ExecStart=/usr/local/sbin/dd-nexmon-rollback
EOF

  cat >/etc/systemd/system/dd-nexmon-rollback.timer <<'EOF'
[Unit]
Description=Rollback de Nexmon a los 10 minutos si no se confirma

[Timer]
OnBootSec=10min
Unit=dd-nexmon-rollback.service

[Install]
WantedBy=timers.target
EOF

  rm -f /root/dd-nexmon-ok
  systemctl daemon-reload
  systemctl disable --now dd-nexmon-rollback.timer >/dev/null 2>&1 || true
  # Sin --now: OnBootSec cuenta desde el próximo arranque.
  systemctl enable dd-nexmon-rollback.timer
}

ensure_debs
repair_dpkg
install_dependencies
backup_firmware
install_driver "${DRIVER_DEB}" "${KERNEL}"
install_firmware

say "Instalando scripts de runtime y configuración"
install_runtime_scripts
write_config
install_rollback_timer

say "Instalación terminada"
cat <<EOF

  Driver:   brcmfmac-nexmon ${DD_DRIVER_VERSION} (DKMS)
  Firmware: Nexmon 7.45.41.46 aislado como brcmfmac43436s-sdio.nexmon.bin
  NVRAM:    43436s (${NVRAM_MODE}); CLM deshabilitado
  Backup:   ${BACKUP}
  Config:   ${DD_CONFIG}
  Usuario:  ${DD_USER} (${DD_HOME})

  El timer de rollback se dispara 10 minutos después del próximo arranque.
  Si el WiFi/SSH vuelve, confirmá y desactivá el timer:

      sudo touch /root/dd-nexmon-ok
      sudo systemctl disable --now dd-nexmon-rollback.timer

  Para verificar sin activar monitor:
      sudo /usr/local/sbin/dd-nexmon-verify
      iw phy | grep -A8 "Supported interface modes"

EOF

if [[ "${NO_REBOOT}" -eq 0 ]]; then
  echo "Reiniciando en 15 segundos. Ctrl-C para cancelar..."
  sleep 15
  reboot
else
  info "No se reinició (--no-reboot); reiniciá manualmente para cargar el driver"
fi
