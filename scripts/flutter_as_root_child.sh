#!/usr/bin/env bash
#
# Root half of scripts/flutter_as_root.sh. Runs the real Flutter tool and then
# gives generated files back to the invoking user so normal (non-root) builds
# keep working afterwards.
set -uo pipefail

: "${DRY_DEVIL_PROJECT_DIR:?}"
: "${DRY_DEVIL_FLUTTER_BIN:?}"
: "${DRY_DEVIL_PROJECT_UID:?}"
: "${DRY_DEVIL_PROJECT_GID:?}"

restore_ownership() {
  for path in \
    build \
    .dart_tool \
    linux/flutter \
    .flutter-plugins \
    .flutter-plugins-dependencies \
    pubspec.lock \
    "${PUB_CACHE:-}"; do
    if [[ -n "${path}" && -e "${path}" ]]; then
      chown -R "${DRY_DEVIL_PROJECT_UID}:${DRY_DEVIL_PROJECT_GID}" "${path}" \
        2>/dev/null || true
    fi
  done
}

trap restore_ownership EXIT

cd "${DRY_DEVIL_PROJECT_DIR}"
restore_ownership
"${DRY_DEVIL_FLUTTER_BIN}" "$@"
status=$?
exit "${status}"
