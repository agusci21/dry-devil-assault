#!/usr/bin/env bash
#
# Runs Flutter as root for debugging nmap raw-socket scans.
#
# Dart Code cannot elevate its `flutter` child process directly, so the
# "Dry Devil · Linux 480x320 (root/sudo)" launch configuration points `customTool`
# at this wrapper. It asks for credentials with sudo+askpass (zenity/kdialog) or
# pkexec, then executes scripts/flutter_as_root_child.sh, which restores
# ownership of the generated Flutter files when the app exits.
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CHILD="${ROOT_DIR}/scripts/flutter_as_root_child.sh"
FLUTTER_BIN="$(command -v flutter || true)"

if [[ -z "${FLUTTER_BIN}" ]]; then
  echo "No se encontró flutter en PATH." >&2
  exit 127
fi

if [[ "$(id -u)" -eq 0 ]]; then
  exec "${CHILD}" "$@"
fi

export DRY_DEVIL_PROJECT_DIR="${ROOT_DIR}"
export DRY_DEVIL_FLUTTER_BIN="${FLUTTER_BIN}"
export DRY_DEVIL_PROJECT_UID="$(id -u)"
export DRY_DEVIL_PROJECT_GID="$(id -g)"
# No se fija un tamaño por defecto: el runner detecta el monitor y elige
# fullscreen en pantallas ≤ 480x320 o ventana normal. La launch config de
# 480x320 define estas variables solo cuando se quiere emular el LCD.
# Root GTK apps cannot use the user's Wayland socket. XWayland works on
# Debian/GNOME and X11 is the native backend on Raspberry Pi OS.
export GDK_BACKEND="${GDK_BACKEND:-x11}"
export PUB_CACHE="${PUB_CACHE:-${HOME}/.pub-cache}"

if command -v sudo >/dev/null 2>&1 &&
  { command -v zenity >/dev/null 2>&1 ||
    command -v kdialog >/dev/null 2>&1 ||
    command -v ssh-askpass >/dev/null 2>&1; }; then
  ASKPASS="$(mktemp)"
  trap 'rm -f "${ASKPASS}"' EXIT
  cat >"${ASKPASS}" <<'EOF'
#!/bin/sh
if command -v zenity >/dev/null 2>&1; then
  exec zenity --password --title="Dry Devil: permiso de root"
elif command -v kdialog >/dev/null 2>&1; then
  exec kdialog --password "Dry Devil: permiso de root"
elif command -v ssh-askpass >/dev/null 2>&1; then
  exec ssh-askpass "Dry Devil: permiso de root"
fi
exit 1
EOF
  chmod +x "${ASKPASS}"
  SUDO_ASKPASS="${ASKPASS}" sudo -E -A "${CHILD}" "$@" || exit $?
  exit 0
fi

if command -v pkexec >/dev/null 2>&1; then
  pkexec env \
    DISPLAY="${DISPLAY:-}" \
    WAYLAND_DISPLAY="${WAYLAND_DISPLAY:-}" \
    XAUTHORITY="${XAUTHORITY:-}" \
    XDG_RUNTIME_DIR="${XDG_RUNTIME_DIR:-}" \
    HOME="${HOME}" \
    PATH="${PATH}" \
    LANG="${LANG:-C.UTF-8}" \
    GDK_BACKEND="${GDK_BACKEND}" \
    PUB_CACHE="${PUB_CACHE}" \
    DRY_DEVIL_PROJECT_DIR="${DRY_DEVIL_PROJECT_DIR}" \
    DRY_DEVIL_FLUTTER_BIN="${DRY_DEVIL_FLUTTER_BIN}" \
    DRY_DEVIL_PROJECT_UID="${DRY_DEVIL_PROJECT_UID}" \
    DRY_DEVIL_PROJECT_GID="${DRY_DEVIL_PROJECT_GID}" \
    DRY_DEVIL_WINDOW_WIDTH="${DRY_DEVIL_WINDOW_WIDTH:-}" \
    DRY_DEVIL_WINDOW_HEIGHT="${DRY_DEVIL_WINDOW_HEIGHT:-}" \
    "${CHILD}" "$@" || exit $?
  exit 0
fi

echo "Instala sudo con zenity/kdialog o pkexec para depurar como root." >&2
exit 1
