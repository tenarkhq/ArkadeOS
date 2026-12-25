#!/usr/bin/bash
# Removes the Bazzite parts ArkadeOS does not need (T002). Fails when the
# removal would take anything else with it, so a Bazzite update cannot
# silently remove more than this list.
set -euo pipefail

remove=(
    # Steam Deck parts of the desktop image
    jupiter-sd-mounting-btrfs
    steamdeck-kde-presets-desktop
    # Android container (the NVIDIA base names it waydroid-nvidia)
    waydroid
    waydroid-selinux
    waydroid-nvidia
    waydroid-nvidia-selinux
    # ROM file previews
    rom-properties
    rom-properties-common
    rom-properties-kf6
    rom-properties-utils
    # Enterprise login (LDAP, Active Directory)
    sssd-client
    sssd-common
    sssd-kcm
    sssd-krb5-common
    sssd-nfs-idmap
    # Toolbox; Distrobox stays
    toolbox
    # Hyper-V and VMware guest tools
    hyperv-daemons
    hyperv-daemons-license
    hypervfcopyd
    hypervkvpd
    hypervvssd
    open-vm-tools
    open-vm-tools-desktop
    # Bazzite's welcome window; the ArkadeOS Portal does its job (T037)
    bazzite-portal
    # Bazzite's updater: the same update (uupd) as the ArkadeOS automatic
    # update and the Portal, plus Bazzite news and a Rebase menu that would
    # turn the machine into a plain Bazzite image (Glass audit 9, 2026-11-14)
    bazzite-updater
    # Cockpit's server-admin pages (no web server on a gaming machine)
    cockpit-bridge
    cockpit-files
    cockpit-networkmanager
    cockpit-podman
    cockpit-selinux
    cockpit-storaged
    cockpit-system
    # Running ARM programs
    qemu-user-static-aarch64
    # The Oxygen global themes (Oxygen Dark, Oxygen Light) and what only
    # they use: cursors, icons, sounds (Roland, 2026-11-03)
    plasma-oxygen
    plasma-oxygen-qt5
    plasma-oxygen-qt6
    oxygen-cursor-themes
    oxygen-icon-theme
    oxygen-sounds
    # Lutris comes from the Portal (Flathub), where it can be chosen and
    # removed; this second one was always in the menu
    lutris
)
# Bazzite's Waydroid restart entry belongs to no package.
rm -f /usr/share/applications/waydroid-container-restart.desktop /usr/libexec/waydroid-container-restart
# Its start at the first login comes with every new user's files.
rm -f /etc/skel/.config/autostart/bazzite-portal.desktop
# Bazzite's news as notifications at every login (Steam Deck images, Bazzite
# releases): they are not about ArkadeOS.
rm -f /etc/xdg/autostart/bazzite-announcement.desktop

installed=()
for pkg in "${remove[@]}"; do
    if rpm -q --quiet "${pkg}"; then
        installed+=("${pkg}")
    else
        echo "not in the base image: ${pkg}"
    fi
done
[[ ${#installed[@]} -gt 0 ]] || exit 0

rpm -qa --qf '%{NAME}\n' | sort -u > /tmp/before
dnf5 -y remove --no-autoremove "${installed[@]}"
rpm -qa --qf '%{NAME}\n' | sort -u > /tmp/after

printf '%s\n' "${installed[@]}" | sort -u > /tmp/wanted
extra=$(comm -23 /tmp/before /tmp/after | comm -23 - /tmp/wanted)
if [[ -n "${extra}" ]]; then
    echo "removal took packages outside the list:" >&2
    echo "${extra}" >&2
    exit 1
fi
