# Brave Origin — distrobox Installationsskript

Brave Origin in einem distrobox Container auf einer beliebigen Linux Distribution installieren.

![Bash](https://img.shields.io/badge/bash-%235100CA?style=flat&logo=bash&logoColor=white) ![Linux](https://img.shields.io/badge/Linux-FCC624?style=flat&logo=linux&logoColor=black)

[Brave Origin](https://brave.com/) (stabiler Channel, Paket `brave-origin`) in einem [distrobox](https://github.com/89luca89/distrobox) Container auf einer beliebigen Linux Distribution mit einem funktionierenden podman oder docker Backend installieren. Brave Origin ist eine eigenständige, schlankere Variante von Brave: Es behält die gleichen Chromium-Sicherheitsupdates und das gleiche Shields-Blockieren von Anzeigen/Trackern wie der reguläre Brave Browser, verzichtet aber auf zusätzliche Funktionen oder ermöglicht deren Deaktivierung (Leo AI, News, Playlist, Rewards, Speedreader, Talk, Tor, VPN, Wallet, Wayback Machine, Web Discovery Project, Telemetrie/P3A). Auf den meisten Plattformen ist Brave Origin ein einmaliger Kauf, unter Linux aber kostenlos. Kein Flatpak erforderlich, keine bestimmte Desktop-Umgebung vorausgesetzt — GNOME und KDE (und weitere) funktionieren gleich gut.

Das Skript setzt nie eine Version fest: `dnf install` auf einem bereits installierten Paket aktualisiert es automatisch auf die neueste im Repository verfügbare Version. Das erneute Ausführen des Installationsskripts (oder ein einfaches `dnf upgrade` im Container) sorgt daher dafür, dass Brave Origin immer auf der aktuellen stabilen Version bleibt.

[English version](README.md)

## Inhaltsverzeichnis

- [Voraussetzungen](#voraussetzungen)
- [Installation](#installation)
- [Brave Origin starten](#brave-origin-starten)
- [Benennungsschema: Paket, Binärdatei und Desktop-Eintrag](#benennungsschema-paket-binärdatei-und-desktop-eintrag)
- [Was das Skript macht](#was-das-skript-macht)
  - [Importieren lokaler CA-Zertifikate](#importieren-lokaler-ca-zertifikate)
  - [RPM Fusion / proprietäre Codecs](#rpm-fusion--proprietäre-codecs)
  - [Kein Keyring-Daemon im Container](#kein-keyring-daemon-im-container)
  - [Hinweis zu `chrome://flags`](#hinweis-zu-chromeflags)
- [Container-Details](#container-details)
- [Erneute Ausführung](#erneute-ausführung)
- [Deinstallation](#deinstallation)
- [Danksagungen](#danksagungen)

## Voraussetzungen

- Eine beliebige Linux Distribution mit distrobox und einem funktionierenden podman oder docker Backend (der Host selbst muss nicht Fedora oder atomic/immutable sein — der Container ist intern Fedora basiert, was rein ein Implementierungsdetail für DNF und Bravos offizielles RPM Repository ist)
- distrobox — Installationsanweisungen für die jeweilige Distribution: https://distrobox.it/#installation
- Eine aktive Internetverbindung (Brave Origin RPM Repository, Container-Image-Download)

## Installation

```bash
bash install-brave-origin.sh
```

Das Skript ist idempotent — ein erneutes Ausführen nach einer erfolgreichen Installation ist sicher und aktualisiert Brave Origin jedes Mal auf die neueste stabile Version.

Standardmäßig wird bei jedem Ausführen ein vorhandener `brave-origin` Container entfernt und neu erstellt, bevor Brave Origin installiert wird. Dies ist sicher: distrobox teilt das `$HOME` des Hosts mit dem Container standardmäßig (Details unten), sodass Bravos Profil, Lesezeichen und andere gespeicherte Daten unter `~/.config` auf dem Host leben, nicht im Container-Dateisystem — diese bleiben erhalten, wenn der Container gelöscht und neu erstellt wird. Das einzige, das verloren geht, ist der Satz der im Container installierten Pakete (Brave Origin selbst, `mesa-va-drivers`, RPM Fusion, `libsecret`), welche das Skript bei jedem Ausführen automatisch neu installiert.

Um einen vorhandenen Container stattdessen beizubehalten (das frühere Standardverhalten), ist die Option `--keep-container` zu verwenden:

```bash
bash install-brave-origin.sh --keep-container
```

Die Option `--importbeta` importiert nach dem Installieren von `brave-origin` (Stable) ein vorhandenes Beta Profil in das Stable Profil:

```bash
bash install-brave-origin.sh --importbeta
```

Dies kopiert den gesamten Inhalt von `~/.config/BraveSoftware/Brave-Origin-Beta` in `~/.config/BraveSoftware/Brave-Origin` (`cp -a`). Dies ist ein einseitiges Zusammenführen, kein symmetrisches Zusammenführen und kein Löschen-dann-Kopieren: Ein vorhandenes Stable Profil bleibt erhalten, aber Dateien aus dem Beta Profil gewinnen bei Namenskonflikten. Danach werden Chromiums Single-Instance-Lock-Dateien (`SingletonLock`, `SingletonCookie`, `SingletonSocket`) aus dem kopierten Ergebnis entfernt, da sie noch auf den Beta Prozess/Socket verweisen und Brave Origin Stable sonst am Starten hindern könnten. Falls kein Profil unter `~/.config/BraveSoftware/Brave-Origin-Beta` vorhanden ist, gibt das Skript nur eine Warnung aus und überspringt diesen Schritt nicht fatal — die restliche Installation verläuft normal. `--importbeta` ist unabhängig von `--keep-container` und kann frei mit diesem kombiniert werden.

## Brave Origin starten

Nach der Installation gibt es zwei Möglichkeiten, Brave Origin zu starten:

- **Application Launcher**: Brave Origin erscheint als eigener Eintrag im Application Launcher des Hosts (über `distrobox-export --app`), genannt „Brave Origin" (ohne den üblichen „(on brave-origin)"-Suffix).
- **Terminal**: Der `brave` Befehl startet den Browser aus dem Container.

`distrobox-export` erstellt selbst keinen Wrapper unter `~/.local/bin` — der einzige Wrapper dort (`~/.local/bin/brave`) kommt rein aus diesem Skript.

## Benennungsschema: Paket, Binärdatei und Desktop-Eintrag

Im Gegensatz zum früheren Beta Channel, bei dem der Paketname, die Binärdatei und der Desktop-Dateiname einheitlich `brave-origin-beta` waren, nutzt der Stable Channel drei verschiedene Namen:

| Zweck | Name |
|-------|------|
| DNF Paketname | `brave-origin` |
| Ausführbare Binärdatei (`Exec=` im Desktop-Eintrag) | `brave-origin-stable` |
| Desktop-Datei im Container / `distrobox-export --app` Argument | `/usr/share/applications/brave-origin.desktop` |

Das `brave-origin` Paket installiert auch einen `update-alternatives` Symlink `/usr/bin/brave-origin`, aber Bravos eigene `.desktop` Datei nutzt explizit `/usr/bin/brave-origin-stable`. Der Terminal-Wrapper dieses Skripts (`~/.local/bin/brave`) folgt bewusst demselben Pfad wie upstream und ruft `brave-origin-stable` auf, nicht den alternatives Symlink.

## Was das Skript macht

1. Bereinigt verwaiste `.desktop` Dateien unter `~/.local/share/applications/`, deren Name beide Wörter „brave" und „origin" (Groß-/Kleinschreibung ignoriert) enthält. Der Name dieses Projekts hat sich mehrmals während der Entwicklung geändert (`brave-browser.desktop` für den regulären Brave Browser, kurz `brave-origin-beta.desktop` für den Beta Channel, nun `brave-origin.desktop` für den Stable Channel), und `distrobox-export --app <name>` erstellt/aktualisiert nur die Desktop-Datei, die dem aktuellen Namen entspricht — Dateien, die unter einem früheren Namen exportiert wurden, werden nicht automatisch entfernt und würden sonst dauerhaft als verwaiste Einträge im Application Launcher bleiben. Das Muster erfordert bewusst beide Wörter „brave" und „origin" anstatt nur „brave", sodass ein unabhängig installierter, regulärer Brave Browser (z.B. `brave-browser.desktop`) nicht versehentlich gelöscht wird. Dieser Schritt läuft unabhängig von `--keep-container`, da er nichts mit dem Container selbst zu tun hat.
2. Erstellt einen Fedora distrobox Container namens `brave-origin` basierend auf `registry.fedoraproject.org/fedora:latest` (immer die aktuelle stabile Fedora Version, unabhängig von der Host Distribution), mit `--no-entry`. Falls der Container bereits vorhanden ist, wird er standardmäßig entfernt und neu erstellt; mit `--keep-container` wird ein vorhandener Container stattdessen behalten. `--no-entry` unterdrückt distrobox-Launcher-Eintrag für diesen Container und verhindert damit Verwirrung durch einen doppelten Eintrag im Application Launcher.
3. Importiert lokale CA-Zertifikate vom Host in den Trust Store des Containers, indem es nach Zertifikatsdateien (`.crt`, `.pem`, `.cer`, `.der`) in konventionellen Verzeichnissen für „lokal hinzugefügte CA-Zertifikate" sucht (`/usr/local/share/ca-certificates` auf Debian/Ubuntu, `/etc/pki/ca-trust/source/anchors` auf Fedora/RHEL, `/etc/pki/trust/anchors` auf openSUSE, `/etc/ca-certificates/trust-source/anchors` auf Arch Linux). Es ist normal, wenn ein Host keine lokalen Zertifikate hat. Der Import ist idempotent und selbstreinigend — bereits importierte Zertifikate werden vor dem Reimportieren gelöscht, sodass ein vom Host entferntes Zertifikat auch beim nächsten Lauf aus dem Container verschwindet. Dieser Schritt läuft vor den Schritten zum Brave GPG-Schlüssel und zum Repository, sodass ein TLS-inspizierender Unternehmens-Proxy während dieser Vorgänge vertraut werden kann.
4. Importiert Bravos offiziellen GPG Schlüssel (`brave-core.asc`) in den Container.
5. Fügt Bravos RPM Repository im Container hinzu (die heruntergeladene Repo-Datei wird vor der Installation validiert, um eine fehlerhafte Fehlerseite auszuschließen). Die Repo ID ist `brave-browser` — das gleiche gemeinsame Repository, aus dem auch der reguläre Brave Browser installiert wird; Brave hostet beide Pakete (`brave-browser` und `brave-origin`) in diesem einen Repo.
6. Installiert `brave-origin` über DNF — ohne Versions-Pin (Details im obigen Hinweis).
7. Installiert den kostenlosen VA-API Driver `mesa-va-drivers` für Hardware Video Decoding.
8. Aktiviert RPM Fusion und tauscht den kostenlosen Driver gegen den proprietären `mesa-va-drivers-freeworld` aus (Details im folgenden Hinweis — Best Effort, nicht kritisch).
9. Installiert `libsecret` (nur Client Bibliothek, Details im folgenden Hinweis).
10. Exportiert einen `.desktop` Eintrag über `distrobox-export --app /usr/share/applications/brave-origin.desktop --export-label none`, sodass Brave Origin im Application Launcher des Hosts erscheint. Der Export nutzt bewusst den absoluten Pfad der Desktop-Datei im Container anstatt eines unscharfen Namensabgleichs für `brave-origin`: ein Namensabgleich würde auch gegen `Exec=`/`Name=` Zeilen anderer sichtbarer `.desktop` Dateien (z.B. distrobox-eigener automatisch erzeugter „Container betreten"-Verknüpfung) verglichen. `--export-label none` unterdrückt zusätzlich den „(on brave-origin)"-Suffix, den `distrobox-export` ansonsten standardmäßig an den Namen anhängt, sodass der Launcher genau „Brave Origin" zeigt.
11. Schreibt zusätzlich einen Terminal-Wrapper nach `~/.local/bin/brave`, welcher `brave-origin-stable` im Container aufruft.

### Importieren lokaler CA-Zertifikate

Das Skript durchsucht konventionelle Verzeichnisse für „lokal hinzugefügte CA-Zertifikate" auf dem Host (`/usr/local/share/ca-certificates` auf Debian/Ubuntu, `/etc/pki/ca-trust/source/anchors` auf Fedora/RHEL, `/etc/pki/trust/anchors` auf openSUSE, `/etc/ca-certificates/trust-source/anchors` auf Arch Linux) nach Zertifikatsdateien (`.crt`, `.pem`, `.cer`, `.der`) und kopiert sie in das Vertrauens-Anker-Verzeichnis des Containers. Der Host wird niemals verändert. Es ist normal, wenn ein Host keine lokalen Zertifikate hat; beim nächsten Lauf werden Zertifikate aus einem früheren Lauf zuerst gelöscht, sodass der Import idempotent und selbstreinigend ist.

Bei diesem Fedora Paket verbindet sich Bravos Binärdatei mit der System NSS Bibliothek `/usr/lib64/libnssckbi.so`, die (über `/etc/alternatives`) zu `/usr/lib64/pkcs11/p11-kit-trust.so` aufgelöst wird — das genaue Modul, das das Anker-Verzeichnis zur Laufzeit ausliest. Importierte Zertifikate werden daher Teil von Bravos tatsächlichem TLS Trust Store, nicht nur des OpenSSL Bundle, das `curl` und `dnf` verwenden. Dies ermöglicht es Brave, hinter einem TLS-inspizierenden Unternehmens-Proxy zu arbeiten. Der Schritt läuft vor den Schritten zum Brave GPG-Schlüssel und zum Repository, sodass die TLS-Inspektion während dieser Vorgänge erfolgreich sein kann.

### RPM Fusion / proprietäre Codecs

Schritt 8 aktiviert RPM Fusion und installiert den proprietären VA-API Driver `mesa-va-drivers-freeworld`, welcher Patent-geschützte/proprietäre Codecs (z.B. H.264) Hardware-dekodieren kann. Dies ist eine bewusste Lizenzentscheidung — RPM Fusion nonfree enthält Software, die in einigen Jurisdiktionen unter Patentkörperung unterliegt. Der Schritt ist Best Effort und nicht fatal: falls er fehlschlägt (z.B. wegen Netzwerkproblemen oder Änderungen bei RPM Fusion), wird die Installation nicht abgebrochen, und der kostenlose Driver aus Schritt 7 bleibt installiert (Software Decoding oder limitierte Hardware Beschleunigung).

### Kein Keyring-Daemon im Container

Das Skript installiert `libsecret` nur als Client Bibliothek, installiert aber bewusst keinen Keyring-Daemon (kein `gnome-keyring`, kein KWallet/`kwallet`) im Container. distrobox teilt standardmäßig den D-Bus Session Bus des Hosts, sodass Bravos libsecret Integration mit dem geheimen Service Provider spricht, der bereits auf dem Host läuft (GNOME Keyring oder KWallet). Ein zusätzlicher Daemon im Container wäre redundant und würde nur um denselben D-Bus Service Namen konkurrieren.

### Hinweis zu `chrome://flags`

Dieses Skript automatisiert keine Brave-Flags oder Befehlszeilenoptionen (z.B. für VA-API Video Beschleunigung unter `chrome://flags`). Flag Namen und Verhalten ändern sich zwischen Brave Versionen; benötigte Flags müssen manuell in `chrome://flags` gesetzt werden.

## Container-Details

| Eigenschaft | Wert |
|---|---|
| Container Name | `brave-origin` |
| Basis Image | `registry.fedoraproject.org/fedora:latest` |
| Paketquelle | [Brave RPM Repository](https://brave-browser-rpm-release.s3.brave.com/) (Repo ID `brave-browser`) |
| Paket | `brave-origin` |
| Binärdatei | `brave-origin-stable` |
| Desktop-Eintrag | `~/.local/share/applications/brave-origin-brave-origin.desktop` |
| Terminal-Wrapper | `~/.local/bin/brave` |

Der verdoppelte Name der Desktop-Datei (`brave-origin-brave-origin.desktop`) ist kein Bug: `distrobox-export` fügt immer dem Namen der Quelldatei im Container (`brave-origin.desktop`) den Container Namen (`brave-origin`) als Präfix hinzu.

## Erneute Ausführung

Das Skript kann sicher erneut ausgeführt werden. Standardmäßig wird ein vorhandener `brave-origin` Container entfernt (`distrobox rm --force`) und dann neu erstellt — die Option `--keep-container` verhindert dies und behält einen vorhandenen Container stattdessen (das frühere Standardverhalten). Brave Origins Profildaten werden beim Löschen und Neuerstellung des Containers bewahrt, da sie auf dem Host leben (Details im Abschnitt „Installation" oben). Der GPG Schlüssel und die Repository Konfiguration werden übersprungen, falls sie bereits vorhanden sind. Lokale CA-Zertifikate vom Host werden bei jedem Lauf in den Container importiert (auch mit `--keep-container`), sodass der Trust Store des Containers mit dem Host synchron bleibt. Paketinstallation über DNF ist idempotent und aktualisiert Brave Origin jedes Mal auf die neueste verfügbare stabile Version, da keine Version festgesetzt wird. Der Terminal-Wrapper `~/.local/bin/brave` wird bei jedem Ausführen neu geschrieben.

## Deinstallation

```bash
bash uninstall-brave-origin.sh
```

Entfernt den Terminal-Wrapper (`~/.local/bin/brave`), den exportierten `.desktop` Eintrag/Einträge und den `brave-origin` distrobox Container. Für die Desktop-Datei wird zunächst der erwartete Pfad `~/.local/share/applications/brave-origin-brave-origin.desktop` entfernt; zusätzlich werden alle anderen Dateien unter `~/.local/share/applications/`, deren Name beide „brave" und „origin" enthalten, entfernt (das gleiche enge Muster, das zur Installationszeit verwendet wird, Details oben) — nicht nur das erste Match, da frühere Installationen mehrere verwaiste Dateien von vorherigen Namenänderungen hinterlassen können.

## Danksagungen

- [Brave](https://brave.com/), für Brave Origin — den Browser, den dieses Installationsskript einrichtet.
- [distrobox](https://github.com/89luca89/distrobox), für das Containerisierungstool, das zum Ausführen verwendet wird.
- [RPM Fusion](https://rpmfusion.org), für die Bereitstellung des proprietären VA-API Drivers (`mesa-va-drivers-freeworld`), den dieses Installationsskript optional tauscht.
- Das [Fedora Projekt](https://fedoraproject.org), für das Fedora Container Basis Image (`registry.fedoraproject.org/fedora:latest`).
