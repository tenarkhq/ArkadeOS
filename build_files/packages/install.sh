#!/usr/bin/bash
# The image's packages, in an image layer of their own (T081): it is rebuilt
# only when the base or a script in this folder changes, not on every change
# to ArkadeOS's own files, which build.sh adds on top in a few minutes. What
# each package is for, and how it is set up, is in the numbered scripts.
set -euo pipefail
here=$(dirname "$(readlink -f "$0")")
nodeps=(--setopt=install_weak_deps=False)

# T002: the Bazzite parts ArkadeOS does not need.
bash "${here}/remove.sh"

# T026: PySide6 for the Portal (arkadeos-portal). It came with the Bazzite
# base until its 2026-11-19 build dropped it, and the Portal could not start.
dnf5 -y install "${nodeps[@]}" python3-pyside6

# T003 (60-gaming.sh): GameMode.
dnf5 -y install "${nodeps[@]}" gamemode gamemode.i686

# T013 (63-asus.sh): asusctl and ROG Control Center. The COPRs go after use:
# the image brings updates, not dnf on the installed system.
dnf5 -y copr enable lukenukem/asus-linux
dnf5 -y install "${nodeps[@]}" asusctl asusctl-rog-gui
dnf5 -y copr disable lukenukem/asus-linux
rm -f /etc/yum.repos.d/_copr:copr.fedorainfracloud.org:lukenukem:asus-linux.repo

# T046, T047: Lenovo Legion and MSI; their driver is signed with the
# ArkadeOS module key (its certificate, also in system_files).
install -Dm0644 "$(dirname "${here}")/arkadeos-mok.der" /etc/pki/arkadeos/arkadeos-mok.der
bash "${here}/legion-msi.sh"

# T042-T045, T052 (64-peripherals.sh): RGB, mice, AIO coolers, fan curves.
dnf5 -y install "${nodeps[@]}" openrgb piper libratbag-ratbagd solaar solaar-udev liquidctl
dnf5 -y copr enable codifryed/CoolerControl
dnf5 -y install "${nodeps[@]}" coolercontrol coolercontrold
dnf5 -y copr disable codifryed/CoolerControl
rm -f /etc/yum.repos.d/_copr:copr.fedorainfracloud.org:codifryed:CoolerControl.repo

# T010 (65-language.sh): Hungarian spelling and hyphenation.
dnf5 -y install "${nodeps[@]}" langpacks-hu hunspell-hu hyphen-hu

# T033 (69-desktop-extras.sh): LACT.
dnf5 -y copr enable ilyaz/LACT
dnf5 -y install "${nodeps[@]}" lact
dnf5 -y copr disable ilyaz/LACT
rm -f /etc/yum.repos.d/_copr:copr.fedorainfracloud.org:ilyaz:LACT.repo

# T038: Polonium, a pinned release checked against its checksum.
polonium_version=1.2.2
polonium_sha256=2609ae7a85d90bd16144dd1fef6dbab44d5f48c25169da264c15809e7763d7f7
tmp=$(mktemp -d)
curl -fsSL --retry 3 -o "${tmp}/polonium.kwinscript" \
    "https://github.com/zeroxoneafour/polonium/releases/download/v${polonium_version}/polonium.kwinscript"
echo "${polonium_sha256}  ${tmp}/polonium.kwinscript" | sha256sum -c -
mkdir -p /usr/share/kwin/scripts/polonium
unzip -q "${tmp}/polonium.kwinscript" -d "${tmp}"
cp -r "${tmp}/pkg/." /usr/share/kwin/scripts/polonium/
# ArkadeOS: tiling switched on in the Portal also takes the windows that are
# open already; Polonium itself only takes the ones opened later (its issue
# 234). And no error at every new window after it was switched off: KWin has
# taken its timer away by then.
python3 - /usr/share/kwin/scripts/polonium/contents/code/main.mjs <<'PY'
import sys
path = sys.argv[1]
text = open(path).read()
for old, new, times in (
    ("  const ctrl = initializeController(api, qmlObjects);\n",
     "  const ctrl = initializeController(api, qmlObjects);\n"
     "  for (const window of api.workspace.windows) {\n"
     "    if (window.normalWindow) controller().workspaceHandler.windowAdded(window);\n"
     "  }\n", 1),
    ("    this.eventTimer.start();\n",
     "    if (typeof this.eventTimer.start === \"function\") this.eventTimer.start();\n", 2),
):
    assert text.count(old) == times, "Polonium changed: check the ArkadeOS patch"
    text = text.replace(old, new)
open(path, "w").write(text)
PY
rm -rf "${tmp}"

# T040: AirPlay receive (UxPlay, Shairport Sync).
dnf5 -y install "${nodeps[@]}" uxplay shairport-sync

# T006 (70-theme.sh): the Inter font, and Solid rebuilt with ArkadeOS's patch
# (solid.sh, its own build stage).
dnf5 -y install "${nodeps[@]}" rsms-inter-fonts
dnf -y -q install /solid/kf6-solid-*.rpm

# T082: the boot screen's animation runs in Plymouth's script module.
dnf5 -y install "${nodeps[@]}" plymouth-plugin-script
