#!/usr/bin/env bash
#
# Reconstruye y reinstala Dry Devil en la Raspberry Pi en un solo paso:
#   1. borra `dist/` para no reutilizar paquetes viejos;
#   2. compila el .deb arm64 con Docker Buildx;
#   3. copia el .deb nuevo a la Pi;
#   4. detiene y desinstala la versión anterior en la Pi;
#   5. instala el .deb copiado;
#   6. reinicia el servicio y muestra los últimos logs.
#
# Uso:
#   ./scripts/redeploy_raspi.sh
#   RASPI_HOST=faci@192.168.1.50 ./scripts/redeploy_raspi.sh
#   REBUILD=0 ./scripts/redeploy_raspi.sh   # sin prompt: reutiliza el .deb
#   REBUILD=1 ./scripts/redeploy_raspi.sh   # sin prompt: compila y reinstala
#   SKIP_BUILD=1 ./scripts/redeploy_raspi.sh
#   FORCE=1 ./scripts/redeploy_raspi.sh
#
# Variables:
#   RASPI_HOST  usuario@host (por defecto faci@faci-pi-zero.local)
#   VERSION     versión del paquete. OPCIONAL: si no se define (o está vacía),
#               buildx.sh autogenera `<base pubspec>+<UTC stamp>.g<hash12>`,
#               p. ej. 0.1.2+20261028T111148Z.gad6bf0b9af9d. Si la definís a
#               mano se propaga tal cual (entonces no hay hash que comparar y
#               siempre se reinstala).
#   PLATFORMS   plataforma Buildx (por defecto linux/arm64)
#   SKIP_BUILD  si vale 1, reutiliza el .deb más reciente de dist/ y NO borra
#               dist/ (es lo único para lo que tiene sentido)
#   FORCE       si vale 1, recompila y reinstala aunque no haya cambios; con
#               SKIP_BUILD=1 solo reinstala (por defecto 0)
#   REBUILD     respuesta al prompt de compilación: 1 = compilar, 0 = reutilizar
#               el .deb. Si no se define y hay terminal, el script pregunta
#               `¿Compilar la app de nuevo? [Y/n]`. En CI (sin TTY) compila por
#               defecto; definí REBUILD=0 para reutilizar el paquete.
#
# Skip por hash:
#   El hash de `.g<hash12>` cubre `lib/` + `pubspec.yaml` + `pubspec.lock`. Si
#   el hash del árbol local coincide con el de la versión instalada en la Pi,
#   no hay cambios: el script termina con `status=skipped` ANTES de borrar
#   dist/, compilar, purgar o reiniciar. `FORCE=1` desactiva ese skip.
#
# El script pide la contraseña de sudo en la Pi una sola vez (desinstalar e
# instalar van en la misma sesión SSH).
#
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd -- "${SCRIPT_DIR}/.." && pwd)"
# shellcheck source=lib/version.sh
source "${SCRIPT_DIR}/lib/version.sh"

RASPI_HOST="${RASPI_HOST:-faci@faci-pi-zero.local}"
# VERSION es opcional: vacía => buildx.sh autogenera el stamp+hash.
VERSION="${VERSION:-}"
PLATFORMS="${PLATFORMS:-linux/arm64}"
SKIP_BUILD="${SKIP_BUILD:-0}"
FORCE="${FORCE:-0}"
REBUILD="${REBUILD:-}"
DIST_DIR="${REPO_ROOT}/dist"

# Pregunta interactiva antes de cualquier compilación o conexión SSH. Así el
# operador decide si gastar varios minutos de Buildx/QEMU o reutilizar el .deb
# que ya está en dist/. Los entornos no interactivos (CI, tuberías) no se
# quedan esperando: compilan por defecto salvo REBUILD=0/SKIP_BUILD=1.
prompt_rebuild() {
  if [[ -n "$REBUILD" ]]; then
    case "$REBUILD" in
      1 | y | Y | yes | YES | s | S | si | SI | sí | SÍ) REBUILD=1 ;;
      0 | n | N | no | NO) REBUILD=0 ;;
      *)
        echo "REBUILD inválido: '${REBUILD}' (usá 1 para compilar o 0 para reutilizar)." >&2
        exit 1
        ;;
    esac
  elif [[ "$SKIP_BUILD" == "1" ]]; then
    REBUILD=0
  elif [[ "$FORCE" == "1" ]]; then
    REBUILD=1
  elif [[ -z "$(dd_latest_deb "$DIST_DIR" arm64 2>/dev/null || true)" ]]; then
    echo "→ No hay ningún .deb en ${DIST_DIR}; hay que compilar."
    REBUILD=1
  elif [[ ! -t 0 ]]; then
    echo "→ Sin terminal interactiva: compilo por defecto (REBUILD=0 para reutilizar el .deb)."
    REBUILD=1
  else
    local answer=""
    read -r -p "¿Compilar la app de nuevo antes de desplegar? [Y/n] " answer || true
    case "${answer:-Y}" in
      [YySs]*) REBUILD=1 ;;
      [Nn]*) REBUILD=0 ;;
      *)
        echo "Respuesta no reconocida; compilo por defecto."
        REBUILD=1
        ;;
    esac
  fi

  if [[ "$REBUILD" == "1" ]]; then
    SKIP_BUILD=0
    # Si el operador pidió compilar, también quiere reinstalar aunque el hash
    # de `lib/` no haya cambiado.
    FORCE=1
    echo "→ Compilar de nuevo: sí (build + reinstalación forzada)."
  else
    SKIP_BUILD=1
    echo "→ Compilar de nuevo: no (reutilizo el .deb más reciente de ${DIST_DIR})."
  fi
}

echo "→ Destino: ${RASPI_HOST}"
prompt_rebuild

SSH_OPTS=(-o ConnectTimeout=10)
# -t solo si hay terminal, para que sudo pueda pedir la contraseña en la Pi
# sin romper ejecuciones no interactivas (CI, scripts).
if [[ -t 0 ]]; then
  SSH_OPTS+=(-t)
fi

if ! LOCAL_HASH="$(dd_source_hash)"; then
  echo "No se pudo calcular el hash del árbol local en ${REPO_ROOT}." >&2
  exit 1
fi

# Versión instalada en la Pi (sin -t: la salida no debe llevar CRLF). El
# `|| true` remoto tolera que el paquete no esté instalado; si falla el SSH en
# sí, se aborta antes de compilar (un build arm64 bajo QEMU es muy lento como
# para descubrir la falta de conexión al final).
REMOTE_STATUS=""
REMOTE_VERSION=""
if ! REMOTE_VERSION_OUT="$(ssh -o ConnectTimeout=10 "$RASPI_HOST" \
  "dpkg-query -W -f='\${Status}|\${Version}' dry-devil 2>/dev/null || true")"; then
  echo "No se pudo conectar por SSH a ${RASPI_HOST}." >&2
  echo "¿Está encendida y resuelve el nombre? Prueba:" >&2
  echo "  RASPI_HOST=${RASPI_HOST} $0" >&2
  exit 1
fi
REMOTE_INFO="${REMOTE_VERSION_OUT%%$'\n'*}"
REMOTE_INFO="${REMOTE_INFO//$'\r'/}"
REMOTE_STATUS="${REMOTE_INFO%%|*}"
REMOTE_VERSION="${REMOTE_INFO##*|}"
REMOTE_VERSION="${REMOTE_VERSION//$'\0'/}"
REMOTE_VERSION="${REMOTE_VERSION#"${REMOTE_VERSION%%[![:space:]]*}"}"
REMOTE_VERSION="${REMOTE_VERSION%"${REMOTE_VERSION##*[![:space:]]}"}"

REMOTE_HASH="$(dd_hash_from_version "$REMOTE_VERSION")"

# Skip por hash igual: nada que compilar, purgar ni reiniciar. Sin hash local
# no hay comparación posible, así que nunca se salta.
if [[ "$FORCE" != "1" && "$REMOTE_STATUS" == "install ok installed" &&
  -n "$LOCAL_HASH" && "$REMOTE_HASH" == "$LOCAL_HASH" ]]; then
  echo "✓ Sin cambios: ${RASPI_HOST} ya tiene el build ${LOCAL_HASH}."
  echo "  Versión instalada: ${REMOTE_VERSION:-<desconocida>}"
  echo "  Para recompilar y reinstalar de todos modos: FORCE=1 $0"
  echo "status=skipped"
  exit 0
fi

if [[ "$SKIP_BUILD" != "1" ]]; then
  # dist/ se vacía a propósito: así el paquete que se instala es siempre el
  # recién compilado y no uno viejo que quedó por ahí.
  echo "→ Borrando ${DIST_DIR} ..."
  rm -rf -- "$DIST_DIR"
  echo "→ Compilando .deb ${VERSION:-<autogenerada>} para ${PLATFORMS} ..."
  (cd "$REPO_ROOT" && PLATFORMS="$PLATFORMS" VERSION="$VERSION" ./scripts/buildx.sh)
else
  echo "→ SKIP_BUILD=1: se reutiliza el .deb más reciente de dist/"
fi

DEB="$(dd_latest_deb "$DIST_DIR" arm64 || true)"
if [[ -z "$DEB" || ! -f "$DEB" ]]; then
  echo "No se encontró ningún dry_devil_*_arm64.deb en ${DIST_DIR}." >&2
  echo "Compilá el paquete con: PLATFORMS=linux/arm64 ./scripts/buildx.sh" >&2
  exit 1
fi
DEB_NAME="$(basename -- "$DEB")"
REMOTE_DEB="/tmp/${DEB_NAME}"

# Aviso suave si el .deb no corresponde al árbol actual (solo posible con
# SKIP_BUILD=1 o VERSION fijada a mano).
DEB_HASH="$(dd_hash_from_deb_name "$DEB_NAME")"
if [[ -n "$DEB_HASH" && -n "$LOCAL_HASH" && "$DEB_HASH" != "$LOCAL_HASH" ]]; then
  echo "⚠ El .deb ${DEB_NAME} no coincide con el hash del árbol (${LOCAL_HASH})." >&2
fi

echo "→ Copiando ${DEB_NAME} a ${RASPI_HOST}:${REMOTE_DEB} ..."
scp -o ConnectTimeout=10 -- "$DEB" "${RASPI_HOST}:${REMOTE_DEB}"

echo "→ Deteniendo y desinstalando la versión anterior en ${RASPI_HOST} ..."
# `pkill -x dry_devil` mata por nombre exacto del proceso: `pkill -f` con la
# ruta también matcheaba el propio `bash -c` remoto (su línea de comandos
# contiene el patrón) y cerraba la sesión SSH a mitad de la desinstalación.
# La variante -f queda anclada con `^` por el mismo motivo.
if ! ssh "${SSH_OPTS[@]}" "$RASPI_HOST" "
  set -e
  arch=\"\$(dpkg --print-architecture)\"
  if [ \"\$arch\" != \"arm64\" ]; then
    echo \"La Pi responde como '\$arch', pero el .deb es arm64.\" >&2
    echo 'Hace falta Raspberry Pi OS de 64 bits (arm64).' >&2
    rm -f '${REMOTE_DEB}'
    exit 1
  fi

  trap 'rm -f ${REMOTE_DEB}' EXIT

  # Autenticación explícita: sudo pide la contraseña una vez y el resto de
  # llamadas de este bloque la reutilizan. Sin terminal (CI, tuberías) sudo no
  # puede preguntar, así que se avisa con un mensaje claro en lugar de dejar
  # fallar cada comando por separado.
  if ! sudo -n true 2>/dev/null; then
    if ! sudo -v; then
      echo 'No se pudo autenticar sudo en la Pi.' >&2
      echo 'sudo necesita una terminal para pedir la contraseña: ejecutá el' >&2
      echo 'script desde una terminal interactiva o configurá NOPASSWD.' >&2
      exit 1
    fi
  fi

  # El purge deshabilita las unidades. Recordar si la app y el screensaver
  # estaban activos para restaurarlos después de instalar: son opciones
  # independientes, no un "modo".
  app_was_enabled=0
  if systemctl is-enabled --quiet dry_devil.service 2>/dev/null; then app_was_enabled=1; fi
  display_was_enabled=0
  if systemctl is-enabled --quiet display-autostart.timer 2>/dev/null; then display_was_enabled=1; fi

  sudo systemctl stop dry_devil 2>/dev/null || true
  sudo pkill -x dry_devil 2>/dev/null || true
  sudo pkill -f '^/opt/dry_devil/dry_devil' 2>/dev/null || true
  if ! sudo apt-get purge -y dry-devil; then
    sudo dpkg --purge dry-devil
  fi
  sudo rm -rf /opt/dry_devil

  echo '→ Instalando el .deb nuevo ...'
  sudo apt-get install -y '${REMOTE_DEB}'

  if [ "\$app_was_enabled" = 1 ]; then
    echo '→ Restaurando inicio automático de la app ...'
    sudo /usr/local/sbin/dry-devil-autostart on || true
    sudo systemctl start graphical.target 2>/dev/null || true
  fi
  if [ "\$display_was_enabled" = 1 ]; then
    echo '→ Restaurando pantalla/screensaver ...'
    sudo /usr/local/sbin/dry-devil-display on || true
  fi
"; then
  echo "Falló la desinstalación/instalación en ${RASPI_HOST}." >&2
  echo "Revisá la salida de arriba y el estado con:" >&2
  echo "  ssh ${RASPI_HOST} 'dpkg -l dry-devil; systemctl status dry_devil'" >&2
  echo "Si el error es de sudo, corré el script desde una terminal interactiva" >&2
  echo "(sudo pide la contraseña en la Pi) o configurá NOPASSWD para ese usuario." >&2
  exit 1
fi

echo "→ Reiniciando el servicio ..."
ssh "${SSH_OPTS[@]}" "$RASPI_HOST" '
  sudo systemctl restart dry_devil 2>/dev/null || sudo systemctl start dry_devil 2>/dev/null || true
  sudo systemctl restart dry-devil-control 2>/dev/null || sudo systemctl start dry-devil-control 2>/dev/null || true
  sudo systemctl restart dry-devil-btshell 2>/dev/null || sudo systemctl start dry-devil-btshell 2>/dev/null || true
'

sleep 2
echo "→ Últimos logs de la Pi:"
ssh "${SSH_OPTS[@]}" "$RASPI_HOST" 'tail -n 80 /var/log/dry_devil/dry_devil.log 2>/dev/null || true'

echo "✓ Reinstalación terminada."
echo "  Si la app no arrancó automáticamente, iniciála con:"
echo "  ssh ${RASPI_HOST} 'sudo systemctl start dry_devil'"
echo "status=installed"
