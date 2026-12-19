#!/usr/bin/bash
# Updates and snapshots (T025): uupd updates the system, Flatpak apps and
# Homebrew every day at 04:00 (Bazzite's timer; the new system starts at the
# next reboot); daily snapshots of the home folders, without the users'
# caches (home-cache).
set -euo pipefail

systemctl is-enabled uupd.timer
# uupd's settings: /etc/uupd when it is there, else its own in /usr/lib/uupd
# (uupd 1.5 moved them there).
uupd_config=/etc/uupd/config.json
[ -e "${uupd_config}" ] || uupd_config=/usr/lib/uupd/config.json
jq -e '.modules.flatpak.disable != true and .modules.system.disable != true' "${uupd_config}"
systemctl enable arkadeos-home-snapshots.service arkadeos-home-cache.service snapper-timeline.timer snapper-cleanup.timer
desktop-file-validate /usr/share/applications/org.arkadeos.Rollback.desktop
# "Restart now" (the update notice, the Portal) asks Plasma's own prompt
# through qdbus-qt6; Fedora 45 no longer has the tool under the name qdbus.
command -v qdbus-qt6 >/dev/null
test -e /usr/share/dbus-1/services/org.kde.LogoutPrompt.service

# T048: the top bar says when an update waits for the reboot.
systemctl --global enable arkadeos-update-notify.timer

# The automatic update on or off in the Portal (Roland, 2026-11-21): the daily
# run asks the setting first (uupd.timer.d), a look at the channel after the
# login and every 6 hours.
systemctl --global enable arkadeos-update-check.timer
