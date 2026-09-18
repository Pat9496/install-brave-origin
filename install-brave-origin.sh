#!/usr/bin/env bash
set -euo pipefail

keep_container=0
import_beta=0
for arg in "$@"; do
    case "$arg" in
        --keep-container) keep_container=1 ;;
        --importbeta) import_beta=1 ;;
        *)
            echo "Error: unknown option '${arg}'" >&2
            exit 1
            ;;
    esac
done

CONTAINER_NAME="brave-origin"
PACKAGE_NAME="brave-origin"
BRAVE_BIN="brave-origin-stable"
APP_DESKTOP_FILE="/usr/share/applications/brave-origin.desktop"
DESKTOP_PATH="${HOME}/.local/share/applications/brave-origin-brave-origin.desktop"
WRAPPER_PATH="${HOME}/.local/bin/brave"
BETA_CONFIG_DIR="${HOME}/.config/BraveSoftware/Brave-Origin-Beta"
STABLE_CONFIG_DIR="${HOME}/.config/BraveSoftware/Brave-Origin"
CONTAINER_CA_ANCHOR_DIR="/etc/pki/ca-trust/source/anchors"
IMPORTED_CA_PREFIX="brave-origin-host-ca-"
# Every distribution keeps locally added CA certificates somewhere else, and
# the host may be running any of them, so all four conventional locations are
# scanned. Only the directories intended for certificates added by the
# administrator are listed here, never the directories holding the
# distribution's own root certificate collection.
HOST_CA_SOURCE_DIRS=(
    "/usr/local/share/ca-certificates"          # Debian, Ubuntu
    "/etc/pki/ca-trust/source/anchors"          # Fedora, RHEL
    "/etc/pki/trust/anchors"                    # openSUSE
    "/etc/ca-certificates/trust-source/anchors" # Arch Linux
)

echo "Cleaning up stale .desktop files from earlier channel/naming changes..."
# The project name changed several times during development (first
# brave-browser.desktop for the regular Brave browser, then briefly
# brave-origin-beta.desktop for the Beta channel, now brave-origin.desktop
# for the Stable channel). distrobox-export --app <name> only creates or
# updates the desktop file matching the current name and does not clean up
# files exported under an earlier name, so those would otherwise remain as
# orphaned entries in the application launcher indefinitely. The pattern
# requires both "brave" and "origin" so that an independently installed,
# regular Brave browser (e.g. brave-browser.desktop) is not accidentally
# deleted along with it.
if [ -d "${HOME}/.local/share/applications" ]; then
    find "${HOME}/.local/share/applications" -maxdepth 1 -type f -iname '*brave*origin*' -print -delete
fi

echo "Checking for distrobox..."
if ! command -v distrobox &>/dev/null; then
    echo "distrobox is not installed. See https://distrobox.it/#installation for installation instructions for your distro."
    exit 1
fi

CONTAINER_IMAGE="registry.fedoraproject.org/fedora:latest"

echo "Checking for existing distrobox container '${CONTAINER_NAME}'..."
# The existence check goes through distrobox itself rather than podman
# directly, since distrobox also works with docker as a backend and podman
# is not necessarily present on the host. The output header line is skipped
# with NR>1 so that a column name like "NAME" is not accidentally recognized
# as a container name.
if ! distrobox list --no-color 2>/dev/null | awk -F'|' 'NR>1{gsub(/^[ \t]+|[ \t]+$/, "", $2); print $2}' | grep -qx "${CONTAINER_NAME}"; then
    echo "Creating distrobox container '${CONTAINER_NAME}' from ${CONTAINER_IMAGE}..."
    distrobox create --name "${CONTAINER_NAME}" --image "${CONTAINER_IMAGE}" --no-entry
    echo "Initialising container (first run may take a moment)..."
    # distrobox create does not wait for initialization to finish; the first
    # enter call triggers the user setup, and that must complete before
    # package commands are run.
    distrobox enter --name "${CONTAINER_NAME}" -- true
elif [ "${keep_container}" -eq 1 ]; then
    echo "Container '${CONTAINER_NAME}' already exists, keeping it (--keep-container given)."
else
    echo "Container '${CONTAINER_NAME}' already exists, removing and recreating it (pass --keep-container to keep it next time)..."
    distrobox rm --force "${CONTAINER_NAME}"
    echo "Creating distrobox container '${CONTAINER_NAME}' from ${CONTAINER_IMAGE}..."
    distrobox create --name "${CONTAINER_NAME}" --image "${CONTAINER_IMAGE}" --no-entry
    echo "Initialising container (first run may take a moment)..."
    distrobox enter --name "${CONTAINER_NAME}" -- true
fi

echo "Importing local CA certificates from the host..."
# Brave links the system NSS libraries, and on Fedora /usr/lib64/libnssckbi.so
# points to p11-kit-trust.so, which reads exactly this anchor directory.
# Certificates placed there therefore end up in the trust store Brave itself
# uses for TLS validation, not just in the OpenSSL bundle used by curl and dnf.
# Only the container is modified; the host's certificate directories are read
# and never written to.
# The step runs before the repository and package steps on purpose: behind a
# TLS-inspecting corporate proxy, the curl and dnf calls below would already
# fail without the corresponding CA certificate.
_host_ca_dirs=()
for _dir in "${HOST_CA_SOURCE_DIRS[@]}"; do
    if [ -d "${_dir}" ]; then
        _host_ca_dirs+=("${_dir}")
    fi
done

_host_ca_files=()
if [ "${#_host_ca_dirs[@]}" -gt 0 ]; then
    # Searched recursively because Debian and Ubuntu explicitly allow
    # subdirectories below /usr/local/share/ca-certificates.
    while IFS= read -r -d '' _cert; do
        _host_ca_files+=("${_cert}")
    done < <(find -L "${_host_ca_dirs[@]}" -type f \
        \( -iname '*.crt' -o -iname '*.pem' -o -iname '*.cer' -o -iname '*.der' \) -print0)
fi

# Certificates from an earlier run are removed first, so that a certificate
# deleted on the host in the meantime also disappears from a container kept
# with --keep-container. The fixed prefix limits the deletion to files this
# script created itself.
distrobox enter --name "${CONTAINER_NAME}" -- bash -c \
    "sudo find '${CONTAINER_CA_ANCHOR_DIR}' -maxdepth 1 -type f -name '${IMPORTED_CA_PREFIX}*' -delete"

if [ "${#_host_ca_files[@]}" -eq 0 ]; then
    echo "No local CA certificates found on the host, nothing to import."
else
    for _cert in "${_host_ca_files[@]}"; do
        # The certificate is piped in through stdin, because the scanned host
        # directories lie outside $HOME and are therefore not visible inside
        # the container. --no-tty is required here: with a terminal attached,
        # the line discipline would corrupt DER certificates. The target name
        # is derived from the full host path, so certificates with the same
        # file name in different directories cannot overwrite each other and
        # every run produces the same names again.
        _rel="${_cert#/}"
        _target="${IMPORTED_CA_PREFIX}${_rel//[^A-Za-z0-9._-]/_}"
        distrobox enter --name "${CONTAINER_NAME}" --no-tty -- bash -c \
            "sudo install -m 0644 /dev/stdin '${CONTAINER_CA_ANCHOR_DIR}/${_target}'" < "${_cert}"
        echo "Imported ${_cert}."
    done
fi

echo "Updating the container's trust store..."
distrobox enter --name "${CONTAINER_NAME}" -- bash -c \
    "sudo update-ca-trust extract"

echo "Importing Brave Origin GPG key..."
# The key is only downloaded if it is not already present locally; the
# actual rpm --import call is idempotent and purely local, so it is safe to
# run again.
distrobox enter --name "${CONTAINER_NAME}" -- bash -c "
    _keyfile='/etc/pki/rpm-gpg/RPM-GPG-KEY-brave-core'
    if [ ! -f \"\${_keyfile}\" ]; then
        _tmpkey=\"\$(mktemp)\"
        curl -sLf 'https://brave-browser-rpm-release.s3.brave.com/brave-core.asc' -o \"\${_tmpkey}\"
        sudo install -m 0644 \"\${_tmpkey}\" \"\${_keyfile}\"
        rm -f \"\${_tmpkey}\"
    fi
    sudo rpm --import \"\${_keyfile}\"
"

echo "Configuring Brave Origin repository..."
distrobox enter --name "${CONTAINER_NAME}" -- bash -c "
    if [ ! -f /etc/yum.repos.d/brave-browser.repo ]; then
        _tmpfile=\"\$(mktemp)\"
        # curl | tee would truncate the target before writing; an incomplete
        # download on failure would leave behind a corrupted file that the
        # idempotency check would treat as valid on subsequent runs.
        curl -sLf 'https://brave-browser-rpm-release.s3.brave.com/brave-browser.repo' -o \"\${_tmpfile}\"
        # An S3 error page (e.g. during a temporary outage) can pass the
        # curl -f check but does not contain a valid repository configuration.
        grep -q 'baseurl=' \"\${_tmpfile}\" || { echo 'ERROR: Downloaded repo file appears invalid' >&2; rm -f \"\${_tmpfile}\"; exit 1; }
        sudo install -m 0644 \"\${_tmpfile}\" /etc/yum.repos.d/brave-browser.repo
        rm -f \"\${_tmpfile}\"
    else
        echo 'Brave Origin repo already configured, skipping.'
    fi
"

echo "Installing Brave Origin..."
# No version pin: "dnf install" on an already-installed package upgrades it
# to the latest version available in the repo. As a result, every re-run
# always automatically installs or updates to the current stable release.
distrobox enter --name "${CONTAINER_NAME}" -- bash -c \
    "sudo dnf install -y ${PACKAGE_NAME}"

if [ "${import_beta}" -eq 1 ]; then
    echo "Importing Beta profile into Stable (--importbeta given)..."
    # This step only affects $HOME on the host and has nothing to do with
    # the distrobox container itself (distrobox shares $HOME unchanged with
    # the host), so it runs directly in this script's own shell instead of
    # via "distrobox enter".
    if [ -d "${BETA_CONFIG_DIR}" ]; then
        mkdir -p "${STABLE_CONFIG_DIR}"
        cp -a "${BETA_CONFIG_DIR}/." "${STABLE_CONFIG_DIR}/"
        # Chromium's single-instance lock files reference the Beta
        # process/socket and become invalid once copied into the Stable
        # profile; if left in place, Brave Origin Stable could mistakenly
        # assume another instance is already running on startup and refuse
        # to start.
        find "${STABLE_CONFIG_DIR}" -maxdepth 1 \( -name 'SingletonLock' -o -name 'SingletonCookie' -o -name 'SingletonSocket' \) -exec rm -f {} +
        echo "Beta profile imported into ${STABLE_CONFIG_DIR}."
    else
        echo "Warning: no Beta profile found at ${BETA_CONFIG_DIR}, skipping --importbeta." >&2
    fi
fi

echo "Installing VA-API hardware video decode driver..."
distrobox enter --name "${CONTAINER_NAME}" -- bash -c \
    "sudo dnf install -y mesa-va-drivers"

echo "Enabling RPM Fusion proprietary VA-API driver (best-effort, non-fatal)..."
# The free mesa-va-drivers driver does not fully cover patent-encumbered
# codecs (e.g. H.264); RPM Fusion provides the proprietary replacement
# driver. This step is allowed to fail on network problems or changes at
# RPM Fusion without aborting the whole installation — the previously
# installed free driver remains in place in that case.
distrobox enter --name "${CONTAINER_NAME}" -- bash -c "
    sudo dnf install -y \
        \"https://mirrors.rpmfusion.org/free/fedora/rpmfusion-free-release-\$(rpm -E %fedora).noarch.rpm\" \
        \"https://mirrors.rpmfusion.org/nonfree/fedora/rpmfusion-nonfree-release-\$(rpm -E %fedora).noarch.rpm\"
    sudo dnf swap -y mesa-va-drivers mesa-va-drivers-freeworld
" || echo "Warning: RPM Fusion / hardware-accelerated codec setup failed, falling back to the free mesa-va-drivers driver (software/limited hardware video decode only)." >&2

echo "Installing libsecret..."
# Only the client library is needed; no keyring daemon (gnome-keyring,
# kwallet) is installed in the container. distrobox shares the host's D-Bus
# session bus by default, so Brave's libsecret integration talks to the
# host's already-running secret service provider (GNOME Keyring or
# KWallet); an additional daemon in the container would be redundant and
# would only compete for the same D-Bus service name.
distrobox enter --name "${CONTAINER_NAME}" -- bash -c \
    "sudo dnf install -y libsecret"

echo "Exporting .desktop file from container..."
# Exporting via the absolute path rather than a fuzzy name match:
# distrobox-export --app <string> greps against Exec=/Name= of all visible
# .desktop files, including distrobox' own auto-generated "enter container"
# shortcut (which would be created without --no-entry on distrobox create).
# The absolute path avoids this collision entirely. --export-label none
# additionally suppresses the "(on brave-origin)" suffix otherwise appended
# by default to the application-launcher name.
distrobox enter --name "${CONTAINER_NAME}" --no-tty -- distrobox-export --app "${APP_DESKTOP_FILE}" --export-label none 2>/dev/null || true

_desktop_file=""
if [ -f "${DESKTOP_PATH}" ]; then
    _desktop_file="${DESKTOP_PATH}"
else
    _found="$(find "${HOME}/.local/share/applications" -maxdepth 1 -iname '*brave*' 2>/dev/null | head -n 1 || true)"
    if [ -n "${_found}" ]; then
        _desktop_file="${_found}"
    fi
fi

if [ -n "${_desktop_file}" ]; then
    echo "Desktop entry available at ${_desktop_file}."
else
    echo "Warning: no exported .desktop file found under ${HOME}/.local/share/applications." >&2
fi

echo "Installing host-side terminal wrapper at ${WRAPPER_PATH}..."
# This wrapper is purely a convenience shortcut provided by this script,
# independent of launching via the application launcher (the exported
# .desktop entry). distrobox-export itself does not create a competing
# wrapper under ~/.local/bin; it is deliberately named "brave" instead of
# "${BRAVE_BIN}", simply because that is the shorter, catchier name.
mkdir -p "${HOME}/.local/bin"
cat > "${WRAPPER_PATH}" <<WRAPPER
#!/usr/bin/env bash
exec distrobox enter --name ${CONTAINER_NAME} -- ${BRAVE_BIN} "\$@"
WRAPPER
chmod 0755 "${WRAPPER_PATH}"

echo "Installation complete."
echo "Launch Brave Origin from the application menu, or from a terminal with 'brave'."
if [ -n "${_desktop_file}" ]; then
    echo "A .desktop entry has been placed at '${_desktop_file}'."
fi
