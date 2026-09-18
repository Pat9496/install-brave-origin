# Brave Origin — distrobox Installer

Install Brave Origin in a distrobox container on any Linux distribution.

![Bash](https://img.shields.io/badge/bash-%235100CA?style=flat&logo=bash&logoColor=white) ![Linux](https://img.shields.io/badge/Linux-FCC624?style=flat&logo=linux&logoColor=black)

Installs [Brave Origin](https://brave.com/) (stable channel, package `brave-origin`) into a [distrobox](https://github.com/89luca89/distrobox) container on any Linux distribution with a working podman or docker backend. Brave Origin is a distinct, leaner variant of Brave: it keeps the same Chromium security updates and the same Shields ad/tracker blocking as the regular Brave browser, but strips out or lets you disable extra features (Leo AI, News, Playlist, Rewards, Speedreader, Talk, Tor, VPN, Wallet, Wayback Machine, Web Discovery Project, telemetry/P3A). On most platforms Brave Origin is a one-time purchase, but it's free on Linux. No Flatpak required, no particular desktop environment assumed — GNOME and KDE (and others) work equally well.

The script never pins a version: `dnf install` on an already-installed package automatically upgrades it to the newest version available in the repo. Re-running the installer (or a plain `dnf upgrade` inside the container) therefore always keeps Brave Origin on the current stable release.

[Deutsche Version](README.de.md)

## Table of contents

- [Prerequisites](#prerequisites)
- [Installation](#installation)
- [Starting Brave](#starting-brave)
- [Naming scheme: package, binary, and desktop entry](#naming-scheme-package-binary-and-desktop-entry)
- [What the script does](#what-the-script-does)
  - [Importing local CA certificates](#importing-local-ca-certificates)
  - [RPM Fusion / proprietary codecs](#rpm-fusion--proprietary-codecs)
  - [No keyring daemon in the container](#no-keyring-daemon-in-the-container)
  - [Note on `chrome://flags`](#note-on-chromeflags)
- [Container details](#container-details)
- [Re-running](#re-running)
- [Uninstallation](#uninstallation)
- [Credits](#credits)

## Prerequisites

- Any Linux distribution with distrobox and a working podman or docker backend (the host itself does not need to be Fedora or atomic/immutable — the container is Fedora-based internally, which is purely an implementation detail for DNF and Brave's official RPM repository)
- distrobox — installation instructions for your distribution: https://distrobox.it/#installation
- An active internet connection (Brave Origin RPM repository, container image download)

## Installation

```bash
bash install-brave-origin.sh
```

The script is idempotent — running it again after a successful installation is safe and updates Brave Origin to the latest stable version each time.

By default, every run removes any existing `brave-origin` container and creates it fresh before installing Brave Origin. This is safe: distrobox shares the host's `$HOME` with the container by default (see below), so Brave's profile, bookmarks, and other saved data under `~/.config` live on the host, not in the container's root filesystem — they survive the container being deleted and recreated unchanged. The only thing lost is the set of packages installed inside the container (Brave Origin itself, `mesa-va-drivers`, RPM Fusion, `libsecret`), which the script reinstalls automatically on every run anyway.

To keep an existing container instead (the previous default behavior), pass the `--keep-container` option:

```bash
bash install-brave-origin.sh --keep-container
```

The `--importbeta` option additionally imports an existing Beta profile into the Stable profile after installing `brave-origin` (Stable):

```bash
bash install-brave-origin.sh --importbeta
```

This copies the entire contents of `~/.config/BraveSoftware/Brave-Origin-Beta` into `~/.config/BraveSoftware/Brave-Origin` (`cp -a`). This is a one-way merge, not a symmetric merge and not a delete-then-copy: an existing Stable profile is preserved, but files from the Beta profile win on any name conflict. Afterward, Chromium's single-instance lock files (`SingletonLock`, `SingletonCookie`, `SingletonSocket`) are removed from the copied result, since they still point to the Beta process/socket and could otherwise prevent Brave Origin Stable from starting. If no profile exists at `~/.config/BraveSoftware/Brave-Origin-Beta`, the script just prints a warning and skips this step non-fatally — the rest of the installation continues normally. `--importbeta` is independent of `--keep-container` and can be combined with it freely.

## Starting Brave

After installation, there are two ways to start Brave Origin:

- **Application launcher**: Brave Origin appears as its own entry in the host's application menu (via `distrobox-export --app`), named "Brave Origin" (without the usual "(on brave-origin)" suffix).
- **Terminal**: the `brave` shortcut launches the browser from the container.

`distrobox-export` itself does not drop its own wrapper under `~/.local/bin` — the only wrapper there (`~/.local/bin/brave`) comes solely from this script.

## Naming scheme: package, binary, and desktop entry

Unlike the earlier Beta channel, where the package name, binary, and desktop filename were all uniformly `brave-origin-beta`, the stable channel uses three distinct names:

| Purpose | Name |
|---------|------|
| DNF package name | `brave-origin` |
| Executable binary (`Exec=` in the desktop entry) | `brave-origin-stable` |
| Desktop file in the container / `distrobox-export --app` argument | `/usr/share/applications/brave-origin.desktop` |

The `brave-origin` package does also install an `update-alternatives` symlink `/usr/bin/brave-origin`, but Brave's own shipped `.desktop` file explicitly invokes `/usr/bin/brave-origin-stable`. This script's terminal wrapper (`~/.local/bin/brave`) deliberately follows the same path as upstream and calls `brave-origin-stable`, not the alternatives symlink.

## What the script does

1. Cleans up orphaned `.desktop` files under `~/.local/share/applications/` whose name contains both "brave" and "origin" (case-insensitive) at the start. This project's name has changed several times during development (`brave-browser.desktop` for the regular Brave browser, briefly `brave-origin-beta.desktop` for the Beta channel, now `brave-origin.desktop` for the Stable channel), and `distrobox-export --app <name>` only creates/updates the desktop file matching the current name — files exported under an earlier name are not automatically removed and would otherwise remain permanently as orphaned entries in the application launcher. The pattern deliberately requires both "brave" and "origin" rather than just "brave", so that an independently installed, regular Brave browser (e.g. `brave-browser.desktop`) isn't accidentally deleted along with it. This step runs regardless of `--keep-container`, since it has nothing to do with the container itself.
2. Creates a Fedora distrobox container named `brave-origin` based on `registry.fedoraproject.org/fedora:latest` (always the current stable Fedora release, independent of the host distribution), with `--no-entry`. If the container already exists, it is by default removed and recreated fresh; with `--keep-container`, an existing container is kept instead. `--no-entry` suppresses distrobox's own automatically generated "enter container" launcher entry for this container, preventing the application menu from being cluttered with a confusing duplicate entry.
3. Imports local CA certificates from the host into the container's trust store, scanning conventional "locally added CA certificate" directories (`/usr/local/share/ca-certificates` on Debian/Ubuntu, `/etc/pki/ca-trust/source/anchors` on Fedora/RHEL, `/etc/pki/trust/anchors` on openSUSE, `/etc/ca-certificates/trust-source/anchors` on Arch Linux) for certificate files (`.crt`, `.pem`, `.cer`, `.der`). It is normal for a host to have no local certificates. The import is idempotent and self-cleaning — previously imported certificates are deleted before reimporting, so a certificate removed from the host also disappears from the container on the next run. This step runs before the Brave GPG key and repository steps so that a TLS-inspecting corporate proxy can be trusted during those operations.
4. Imports Brave's official GPG key (`brave-core.asc`) into the container.
5. Adds Brave's RPM repository inside the container (the downloaded repo file is validated before installation to rule out a broken error page instead of the real file). The repo ID is `brave-browser` — the same shared repository that the regular Brave browser is also installed from; Brave hosts both packages (`brave-browser` and `brave-origin`) in this one repo.
6. Installs `brave-origin` via DNF — without a version pin, see the note above.
7. Installs the free VA-API driver `mesa-va-drivers` for hardware video decoding.
8. Enables RPM Fusion and swaps the free driver for the proprietary `mesa-va-drivers-freeworld` (see note below — best-effort, non-critical).
9. Installs `libsecret` (client library only, see note below).
10. Exports a `.desktop` entry via `distrobox-export --app /usr/share/applications/brave-origin.desktop --export-label none`, so Brave Origin shows up in the host's application launcher. The export deliberately uses the desktop file's absolute path inside the container rather than a fuzzy name match on `brave-origin` as a string: a name match would also match against `Exec=`/`Name=` lines of other visible `.desktop` files (e.g. distrobox's own automatically generated "enter container" shortcut, which would exist if `--no-entry` weren't set), which can lead to the wrong icon being applied to the exported entry. `--export-label none` additionally suppresses the "(on brave-origin)" suffix otherwise appended by default to the launcher name, so the launcher shows exactly "Brave Origin".
11. Additionally writes its own terminal wrapper to `~/.local/bin/brave`, which invokes `brave-origin-stable` in the container.

### Importing local CA certificates

The script scans the host's conventional "locally added CA certificate" directories (`/usr/local/share/ca-certificates` on Debian/Ubuntu, `/etc/pki/ca-trust/source/anchors` on Fedora/RHEL, `/etc/pki/trust/anchors` on openSUSE, `/etc/ca-certificates/trust-source/anchors` on Arch Linux) for certificate files (`.crt`, `.pem`, `.cer`, `.der`) and copies them into the container's trust-anchor directory. The host is never modified. It is normal for a host to have no local certificates; on the next run, any certificates from a previous run are deleted first, so the import is idempotent and self-cleaning.

On this Fedora package, Brave's binary links the system NSS library `/usr/lib64/libnssckbi.so`, which resolves (via `/etc/alternatives`) to `/usr/lib64/pkcs11/p11-kit-trust.so` — the exact module that reads the anchors directory at runtime. Imported certificates therefore become part of Brave's actual TLS trust store, not merely the OpenSSL bundle that `curl` and `dnf` use. This allows Brave to work behind a TLS-inspecting corporate proxy. The step runs before the Brave GPG key and repository steps so that TLS inspection during those operations can succeed.

### RPM Fusion / proprietary codecs

Step 8 enables RPM Fusion and installs the proprietary VA-API driver `mesa-va-drivers-freeworld`, which can hardware-decode patent-encumbered/proprietary codecs (e.g. H.264). This is a deliberate licensing decision — RPM Fusion nonfree contains software that is subject to patent restrictions in some jurisdictions. The step is best-effort and non-fatal: if it fails (e.g. due to network issues or changes at RPM Fusion), the installation does not abort, and the free driver from step 7 remains installed (software decoding or limited hardware acceleration).

### No keyring daemon in the container

The script installs `libsecret` only as a client library, but deliberately does not install a keyring daemon (no `gnome-keyring`, no KWallet/`kwallet`) inside the container. distrobox shares the host's D-Bus session bus by default, so Brave's libsecret integration talks to the secret-service provider already running on the host (GNOME Keyring or KWallet). An additional daemon inside the container would be redundant and would only compete for the same D-Bus service name.

### Note on `chrome://flags`

This script does not automate any Brave flags or command-line options (e.g. for VA-API video acceleration under `chrome://flags`). Flag names and behavior change between Brave versions; any needed flags must be set manually in `chrome://flags`.

## Container details

| Item | Value |
|------|-------|
| Container name | `brave-origin` |
| Base image | `registry.fedoraproject.org/fedora:latest` |
| Package source | [Brave RPM repository](https://brave-browser-rpm-release.s3.brave.com/) (repo ID `brave-browser`) |
| Package | `brave-origin` |
| Binary | `brave-origin-stable` |
| Desktop entry | `~/.local/share/applications/brave-origin-brave-origin.desktop` |
| Terminal wrapper | `~/.local/bin/brave` |

The doubled name of the desktop file (`brave-origin-brave-origin.desktop`) is not a bug: `distrobox-export` always prefixes the source file's filename inside the container (`brave-origin.desktop`) with the container name (`brave-origin`).

## Re-running

The script can safely be run again. By default, an existing `brave-origin` container is removed (`distrobox rm --force`) and then recreated fresh — the `--keep-container` option prevents this and keeps an existing container instead (the previous default behavior). Brave Origin's profile data is preserved when the container is deleted and recreated, since it lives on the host (see the "Installation" section above for details). The GPG key and repository configuration are skipped if they already exist. Local CA certificates from the host are imported into the container on every run (including with `--keep-container`), so the container's trust store stays in sync with the host. Package installation via DNF is idempotent and updates Brave Origin to the latest available stable version each time, since no version is pinned. The terminal wrapper `~/.local/bin/brave` is rewritten on every run.

## Uninstallation

```bash
bash uninstall-brave-origin.sh
```

Removes the terminal wrapper (`~/.local/bin/brave`), the exported `.desktop` entry/entries, and the `brave-origin` distrobox container. For the desktop file, the expected path `~/.local/share/applications/brave-origin-brave-origin.desktop` is removed first; in addition, all other files under `~/.local/share/applications/` whose name contains both "brave" and "origin" are removed (the same tight pattern used for install-time cleanup, see above) — not just the first match, since earlier installations may have left behind several orphaned files from previous naming changes.

## Credits

- [Brave](https://brave.com/), for Brave Origin—the browser this installer sets up.
- [distrobox](https://github.com/89luca89/distrobox), for the containerization tool used to run it.
- [RPM Fusion](https://rpmfusion.org), for providing the proprietary VA-API driver (`mesa-va-drivers-freeworld`) this installer optionally swaps in.
- The [Fedora Project](https://fedoraproject.org), for the Fedora container base image (`registry.fedoraproject.org/fedora:latest`).
