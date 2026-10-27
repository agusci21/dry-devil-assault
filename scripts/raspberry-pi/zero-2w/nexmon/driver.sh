#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
#
# driver.sh — instala el driver brcmfmac-nexmon por DKMS para un único kernel.
#
# La función install_driver DEB KERNEL es idempotente y evita que DKMS compile
# para rpt-rpi-2712 (Pi 5) o para kernels distintos del actual: en una Zero 2 W
# un build doble puede tardar 10–20 min y terminar en reinicio por falta de RAM.
#
# Uso directo:
#   sudo ./driver.sh vendor/brcmfmac-nexmon-dkms_6.18.39.3_all.deb
#   sudo ./driver.sh vendor/brcmfmac-nexmon-dkms_6.18.39.3_all.deb "$(uname -r)"

set -Eeuo pipefail

SCRIPT_DIR="${SCRIPT_DIR:-$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)}"
if ! declare -F say >/dev/null 2>&1; then
  # shellcheck source=lib.sh
  source "${SCRIPT_DIR}/lib.sh"
fi

DD_DRIVER_VERSION="6.18.39.3"
DD_DRIVER_PACKAGE="brcmfmac-nexmon-dkms"
DD_DRIVER_MODULE="brcmfmac-nexmon"
DD_DRIVER_SRC="/usr/src/brcmfmac-nexmon-${DD_DRIVER_VERSION}"

_dd_driver_status_installed() {
  local kernel="$1"
  local status line

  status="$(dkms status 2>/dev/null || true)"
  while IFS= read -r line; do
    if [[ "${line}" == *"${DD_DRIVER_MODULE}/${DD_DRIVER_VERSION}, ${kernel}"* \
       && "${line}" == *"installed"* ]]; then
      return 0
    fi
  done <<<"${status}"
  return 1
}

_dd_driver_module_present() {
  local kernel="$1"
  compgen -G "/lib/modules/${kernel}/updates/dkms/brcmfmac.ko*" >/dev/null
}

_dd_driver_verify_modinfo() {
  local path
  path="$(modinfo -n brcmfmac 2>/dev/null || true)"
  info "modinfo -n brcmfmac -> ${path:-<no disponible>}"
  [[ -n "${path}" ]] || die "modinfo no encontró el módulo brcmfmac"
  [[ "${path}" == *"/updates/"* ]] \
    || die "el módulo no quedó en /updates/ (${path}); revisá DKMS y depmod antes de reiniciar"
}

# Extrae usr/src/brcmfmac-nexmon-<versión> del .deb si todavía no está en /usr/src.
_dd_driver_extract_source() {
  local deb="$1"
  local tmp

  [[ -f "${deb}" ]] || die "no existe el .deb del driver: ${deb}"

  if [[ -d "${DD_DRIVER_SRC}" ]]; then
    if [[ -f "${DD_DRIVER_SRC}/dkms.conf" ]]; then
      return 0
    fi
    warn "las fuentes de ${DD_DRIVER_SRC} están incompletas; se reemplazan"
    rm -rf "${DD_DRIVER_SRC}"
  fi

  info "Extrayendo las fuentes del driver desde ${deb}"
  tmp="$(mktemp -d)"
  if ! dpkg-deb -x "${deb}" "${tmp}"; then
    rm -rf "${tmp}"
    die "no se pudo extraer ${deb}"
  fi

  if [[ ! -d "${tmp}/usr/src/brcmfmac-nexmon-${DD_DRIVER_VERSION}" ]]; then
    rm -rf "${tmp}"
    die "el .deb no contiene usr/src/brcmfmac-nexmon-${DD_DRIVER_VERSION}"
  fi

  mkdir -p /usr/src
  cp -a "${tmp}/usr/src/brcmfmac-nexmon-${DD_DRIVER_VERSION}" /usr/src/
  rm -rf "${tmp}"
}

# Restringe dkms.conf al kernel actual y fuerza un único job en el Makefile.
_dd_driver_patch_sources() {
  local kernel="$1"
  local conf="${DD_DRIVER_SRC}/dkms.conf"
  local makefile="${DD_DRIVER_SRC}/Makefile"
  local kernel_re

  [[ -d "${DD_DRIVER_SRC}" ]] || die "no existe ${DD_DRIVER_SRC}"
  [[ -f "${conf}" ]] || die "no existe ${conf}"

  kernel_re="^$(printf '%s' "${kernel}" | sed 's/[][\\.^$*+?(){}|]/\\&/g')$"

  if grep -q '^PROCS_NUM=' "${conf}"; then
    sed -i 's/^PROCS_NUM=.*/PROCS_NUM=1/' "${conf}"
  else
    printf '\nPROCS_NUM=1\n' >>"${conf}"
  fi

  # BUILD_EXCLUSIVE_KERNEL evita que DKMS compile para rpt-rpi-2712 (Pi 5).
  sed -i '/^BUILD_EXCLUSIVE_KERNEL=/d' "${conf}"
  printf '\nBUILD_EXCLUSIVE_KERNEL="%s"\n' "${kernel_re}" >>"${conf}"

  if [[ -f "${makefile}" ]]; then
    # El fork ignora PROCS_NUM y usa -j$(nproc); forzar un solo job.
    sed -i -e 's/-j`nproc`/-j1/g' -e 's/-j\$(nproc)/-j1/g' "${makefile}"
  else
    warn "no existe ${makefile}; no se pudo forzar make -j1"
  fi

  grep -q '^PROCS_NUM=1' "${conf}" \
    || die "no se pudo fijar PROCS_NUM=1 en ${conf}"
  grep -q '^BUILD_EXCLUSIVE_KERNEL=' "${conf}" \
    || die "no se pudo fijar BUILD_EXCLUSIVE_KERNEL en ${conf}"
  info "dkms.conf restringido a ${kernel} (PROCS_NUM=1, un solo job)"
}

# install_driver DEB KERNEL
install_driver() {
  local deb="${1:-}"
  local kernel="${2:-}"
  local pkg_status=""

  [[ -n "${deb}" ]] || die "uso: install_driver DEB KERNEL"
  [[ -n "${kernel}" ]] || die "uso: install_driver DEB KERNEL"
  [[ "${kernel}" == "$(uname -r)" ]] \
    || die "solo se compila para el kernel actual ($(uname -r)); pediste ${kernel}"
  [[ "${kernel}" != *"rpt-rpi-2712"* ]] \
    || die "este toolkit no compila para ${kernel} (Pi 5); ejecutalo en la Zero 2 W"
  [[ -f "${deb}" ]] || die "no existe el .deb del driver: ${deb}"
  [[ -d "/lib/modules/${kernel}/build" ]] \
    || die "faltan los headers de ${kernel}; instalá linux-headers-${kernel}"

  if _dd_driver_status_installed "${kernel}" && _dd_driver_module_present "${kernel}"; then
    info "brcmfmac-nexmon ${DD_DRIVER_VERSION} ya está instalado para ${kernel}; no se recompila"
    _dd_driver_verify_modinfo
    return 0
  fi

  # 1. Desempaquetar solo si el paquete no está ya instalado. Si dpkg se queja
  # porque estaba desempaquetado a medias, se sigue con las fuentes.
  pkg_status="$(dpkg-query -W -f='${Status}' "${DD_DRIVER_PACKAGE}" 2>/dev/null || true)"
  if [[ "${pkg_status}" != *"install ok installed"* ]]; then
    info "Desempaquetando ${DD_DRIVER_PACKAGE}"
    if ! dpkg --unpack "${deb}"; then
      warn "dpkg --unpack falló; continúo (puede estar ya desempaquetado)"
    fi
  fi

  # 2. Fuentes en /usr/src.
  _dd_driver_extract_source "${deb}"

  # 3 y 4. dkms.conf + Makefile, ANTES de cualquier configure/reconfigure.
  _dd_driver_patch_sources "${kernel}"

  # Un build DKMS viejo conserva una copia del dkms.conf original; eliminarlo
  # antes del configure evita que compile para rpt-rpi-2712.
  if [[ -d "/var/lib/dkms/${DD_DRIVER_MODULE}/${DD_DRIVER_VERSION}" ]]; then
    info "Limpiando el estado DKMS anterior de ${DD_DRIVER_MODULE}/${DD_DRIVER_VERSION}"
    dkms remove -m "${DD_DRIVER_MODULE}" -v "${DD_DRIVER_VERSION}" --all >/dev/null 2>&1 || true
    rm -rf "/var/lib/dkms/${DD_DRIVER_MODULE}/${DD_DRIVER_VERSION}"
  fi

  # 5. Configurar/reconfigurar el paquete sin preguntas interactivas.
  export DEBIAN_FRONTEND=noninteractive
  pkg_status="$(dpkg-query -W -f='${Status}' "${DD_DRIVER_PACKAGE}" 2>/dev/null || true)"
  info "Compilando ${DD_DRIVER_MODULE} ${DD_DRIVER_VERSION} para ${kernel}; en la Zero 2 W puede tardar 10–20 min"
  if [[ "${pkg_status}" == *"install ok installed"* ]]; then
    dpkg-reconfigure "${DD_DRIVER_PACKAGE}" \
      || warn "dpkg-reconfigure falló; se intenta el camino manual de DKMS"
  else
    dpkg --configure "${DD_DRIVER_PACKAGE}" \
      || warn "dpkg --configure falló; se intenta el camino manual de DKMS"
  fi

  # 6. Verificación y fallback manual.
  if ! { _dd_driver_status_installed "${kernel}" && _dd_driver_module_present "${kernel}"; }; then
    warn "DKMS no dejó el módulo instalado; reintentando con add/build/install"
    dkms remove -m "${DD_DRIVER_MODULE}" -v "${DD_DRIVER_VERSION}" --all >/dev/null 2>&1 || true
    rm -rf "/var/lib/dkms/${DD_DRIVER_MODULE}/${DD_DRIVER_VERSION}"
    dkms add -m "${DD_DRIVER_MODULE}" -v "${DD_DRIVER_VERSION}"
    dkms build -m "${DD_DRIVER_MODULE}" -v "${DD_DRIVER_VERSION}" -k "${kernel}" --force
    dkms install -m "${DD_DRIVER_MODULE}" -v "${DD_DRIVER_VERSION}" -k "${kernel}" --force
    depmod -a "${kernel}"
    # Cerrar el estado del paquete si había quedado a medias. DKMS ya tiene el
    # módulo, así que esto no debería recompilar.
    dpkg --configure "${DD_DRIVER_PACKAGE}" >/dev/null 2>&1 || true
  fi

  _dd_driver_status_installed "${kernel}" \
    || die "DKMS no reporta ${DD_DRIVER_MODULE}/${DD_DRIVER_VERSION} instalado para ${kernel}"
  _dd_driver_module_present "${kernel}" \
    || die "no hay brcmfmac.ko* en /lib/modules/${kernel}/updates/dkms/"
  _dd_driver_verify_modinfo
  info "Driver ${DD_DRIVER_MODULE} ${DD_DRIVER_VERSION} instalado y verificado para ${kernel}"
}

if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
  if [[ $# -lt 1 || $# -gt 2 ]]; then
    die "uso: $0 DEB [KERNEL]"
  fi
  require_root
  install_driver "$1" "${2:-$(uname -r)}"
fi
