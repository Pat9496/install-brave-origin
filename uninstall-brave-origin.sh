#!/usr/bin/env bash
set -euo pipefail

CONTAINER_NAME="brave-origin"
DESKTOP_PATH="${HOME}/.local/share/applications/brave-origin-brave-origin.desktop"
WRAPPER_PATH="${HOME}/.local/bin/brave"

echo "Removing terminal wrapper ${WRAPPER_PATH}..."
if [ -e "${WRAPPER_PATH}" ]; then
    rm -f -- "${WRAPPER_PATH}"
    echo "Removed ${WRAPPER_PATH}."
else
    echo "${WRAPPER_PATH} not found, nothing to do."
fi

echo "Removing desktop entry..."
_removed_any=0
if [ -f "${DESKTOP_PATH}" ]; then
    rm -f -- "${DESKTOP_PATH}"
    echo "Removed ${DESKTOP_PATH}."
    _removed_any=1
fi

# Earlier development states of this project may have left behind several
# differently named desktop files (see install-brave-origin.sh); therefore
# all matching hits are removed here, not just the first one. The pattern
# requires both "brave" and "origin" so that an independently installed,
# regular Brave browser is not accidentally deleted along with it.
if [ -d "${HOME}/.local/share/applications" ]; then
    while IFS= read -r -d '' _found; do
        rm -f -- "${_found}"
        echo "Removed ${_found}."
        _removed_any=1
    done < <(find "${HOME}/.local/share/applications" -maxdepth 1 -type f -iname '*brave*origin*' -print0)
fi

if [ "${_removed_any}" -eq 0 ]; then
    echo "No exported .desktop file found, nothing to do."
fi

echo "Removing distrobox container '${CONTAINER_NAME}'..."
if command -v distrobox &>/dev/null && distrobox list --no-color 2>/dev/null | awk -F'|' 'NR>1{gsub(/^[ \t]+|[ \t]+$/, "", $2); print $2}' | grep -qx "${CONTAINER_NAME}"; then
    distrobox rm --force "${CONTAINER_NAME}"
    echo "Removed container '${CONTAINER_NAME}'."
else
    echo "Container '${CONTAINER_NAME}' not found, nothing to do."
fi

echo "Uninstall complete."
