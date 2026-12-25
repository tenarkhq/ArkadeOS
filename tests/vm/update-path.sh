#!/usr/bin/bash
# Update path (T051): a VM installed from the previous ArkadeOS build is used
# a little (a setting changed, a file saved), then updates to the new build
# without reinstalling. After the reboot it runs the new build, reaches the
# desktop, and the user's setting, file and apps are still there. Then it
# goes back to the previous build by its dated tag, the way a build from the
# last 90 days is picked (T036).
# Usage: update-path.sh <raw disk> <root ssh private key> <out dir> <push command> [previous tag]
set -euo pipefail

disk=$1 key=$2 out=$3 push=$4 old_tag=${5:-}
mkdir -p "${out}"
out=$(readlink -f "${out}")
qmp=${out}/qmp.sock

ssh_vm() {
    ssh -n -i "${key}" -p 2222 -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null \
        -o ConnectTimeout=5 -o LogLevel=ERROR root@127.0.0.1 "$@"
}
shot() {
    printf '%s\n' '{"execute":"qmp_capabilities"}' \
        "{\"execute\":\"screendump\",\"arguments\":{\"filename\":\"${out}/$1.ppm\"}}" |
        socat - "UNIX-CONNECT:${qmp}" >/dev/null
    sleep 1
    convert "${out}/$1.ppm" "${out}/$1.png" && rm "${out}/$1.ppm"
}
wait_ssh() {
    local ok=0
    for _ in $(seq 150); do
        if ssh_vm true 2>/dev/null; then ok=$((ok + 1)); [[ ${ok} -ge 3 ]] && return 0; else ok=0; fi
        sleep 5
    done
    echo "no SSH answer from the VM" >&2
    return 1
}
failed=0
check() {
    if ssh_vm "$2" >/dev/null 2>&1; then echo "ok $1" >> "${out}/update-path.txt"
    else echo "FAILED $1" >> "${out}/update-path.txt"; failed=1; fi
}
desktop() {
    for _ in $(seq 60); do
        ssh_vm 'pgrep -u arkade -x plasmashell' >/dev/null && return 0
        sleep 5
    done
    return 1
}

qemu-system-x86_64 -enable-kvm -cpu host -smp 4 -m 8G -machine q35 \
    -drive if=pflash,format=raw,readonly=on,file=/usr/share/OVMF/OVMF_CODE_4M.fd \
    -drive file="${disk}",if=virtio,format=raw \
    -device virtio-vga -display none \
    -nic user,model=virtio-net-pci,hostfwd=tcp:127.0.0.1:2222-:22 \
    -serial file:"${out}/serial.log" -qmp unix:"${qmp}",server,nowait \
    -daemonize -pidfile "${out}/qemu.pid"
wait_ssh
ssh_vm "timeout 600 systemctl is-system-running --wait" || true

# The previous build in use: a user with a changed setting and a file.
ssh_vm 'useradd -m -G wheel arkade &&
    mkdir -p /etc/plasmalogin.conf.d &&
    printf "[Autologin]\nUser=arkade\nSession=plasma.desktop\n" > /etc/plasmalogin.conf.d/00-vm-test.conf &&
    systemctl restart plasmalogin'
desktop || { shot old-desktop-missing; echo "FAILED desktop on the previous build" >> "${out}/update-path.txt"; exit 1; }
sleep 30
shot old-desktop
ssh_vm 'runuser -u arkade -- env HOME=/home/arkade kwriteconfig6 --file kwinrc --group Windows --key FocusPolicy FocusFollowsMouse &&
    runuser -u arkade -- sh -c "echo keep > /home/arkade/keep.txt" &&
    runuser -u arkade -- sh -c "mkdir -p /home/arkade/.cache/union && echo old > /home/arkade/.cache/union/old-style" &&
    rm -f /home/arkade/.local/state/arkadeos/migrations/013-union-cache.sh'
before=$(ssh_vm "bootc status --json | jq -r .status.booted.image.imageDigest")
ssh_vm 'flatpak list --app --columns=application' | sort > "${out}/apps-before.txt" || true

# The update, the way a user gets it.
eval "${push}"
ssh_vm 'bootc upgrade' > "${out}/upgrade.txt" 2>&1 || true
ssh_vm 'systemctl reboot' || true
sleep 40
wait_ssh
ssh_vm "timeout 600 systemctl is-system-running --wait" || true
ssh_vm 'systemctl --failed --no-legend --plain' | tee "${out}/failed-units.txt"
desktop || shot new-desktop-missing
sleep 30
shot new-desktop
ssh_vm 'flatpak list --app --columns=application' | sort > "${out}/apps-after.txt" || true

check "runs the new build" "test \"\$(bootc status --json | jq -r .status.booted.image.imageDigest)\" != '${before}' &&
    test -f /usr/share/arkadeos/apps.list"
check "desktop starts" 'pgrep -u arkade -x plasmashell'
check "no failed services" 'test -z "$(systemctl --failed --no-legend --plain)"'
check "user setting kept" 'test "$(runuser -u arkade -- env HOME=/home/arkade kreadconfig6 --file kwinrc --group Windows --key FocusPolicy)" = FocusFollowsMouse'
check "user file kept" 'test -f /home/arkade/keep.txt'
check "update steps ran for the user" 'test -d /home/arkade/.local/state/arkadeos/migrations'
# Breeze and one taskbar instead of WhiteSur, the top bar and the dock
# (Roland, 2026-11-04): the dock's app icons move to the taskbar, Game Mode
# leaves, the Portal joins. ArkadeOS Glass (T086, 2026-11-13): the taskbar
# becomes the glass bar, the look the glass one, and every window one glass
# with the Darkly style (009). The glass step waits for the desktop, Plasma
# writes its file a little later. Dolphin shows its menu bar.
for _ in $(seq 30); do
    ssh_vm 'test -e /home/arkade/.local/state/arkadeos/migrations/004-breeze-taskbar.sh &&
        test -e /home/arkade/.local/state/arkadeos/migrations/008-glass.sh &&
        test -e /home/arkade/.local/state/arkadeos/migrations/009-darkly.sh &&
        test -e /home/arkade/.local/state/arkadeos/migrations/011-no-akku-on-charger.sh &&
        test -e /home/arkade/.local/state/arkadeos/migrations/013-union-cache.sh &&
        test -e /home/arkade/.local/state/arkadeos/migrations/early-002-dark-default.sh &&
        test -e /home/arkade/.local/state/arkadeos/migrations/early-001-widgets-gone-from-the-image.sh' && break
    sleep 5
done
sleep 15
shot new-taskbar
taskbar=$(base64 -w0 "$(dirname "$0")/taskbar.py")
check "top bar and dock became one glass taskbar, Portal on it" "echo ${taskbar} | base64 -d | python3 - /home/arkade/.config/plasma-org.kde.plasma.desktop-appletsrc /home/arkade/.config/plasmashellrc"
check "ArkadeOS Glass look after the update" 'f=/home/arkade/.config; cat $f/kdeglobals $f/kdedefaults/kdeglobals 2>/dev/null | grep -m1 ^ColorScheme= | grep -qE "^ColorScheme=ArkadeOSGlass(Light|Dark)$" &&
    cat $f/kdeglobals $f/kdedefaults/kdeglobals 2>/dev/null | grep -m1 ^widgetStyle= | grep -qx widgetStyle=Darkly'
# The previous build may already carry step 013 and have run it at its first
# login; its state is taken away above, as on a machine that never ran it.
check "System Settings' style cache from the old build gone (013)" 'test ! -e /home/arkade/.cache/union/old-style'
# ArkadeOS Dark is the default from 2026-11-16, without the day/night switch:
# the previous build's user followed the old default, so the update brings
# the dark look and the switch off (early 002).
check "ArkadeOS Dark after the update, day/night switch off (early 002)" 'f=/home/arkade/.config; u="runuser -u arkade -- env HOME=/home/arkade kreadconfig6 --group KDE --key";
    test "$($u LookAndFeelPackage)" = org.arkadeos.dark.desktop && test "$($u AutomaticLookAndFeel)" = false &&
    cat $f/kdeglobals $f/kdedefaults/kdeglobals 2>/dev/null | grep -m1 ^ColorScheme= | grep -qx ColorScheme=ArkadeOSGlassDark'
ssh_vm 'ls -la --time-style=full-iso /home/arkade/.cache/union /home/arkade/.local/state/arkadeos/migrations 2>&1' > "${out}/union-cache.txt" 2>&1 || true
# Dolphin drops MenuBar=Enabled when it closes with the menu bar shown.
check "menu bar in Dolphin after the update" '! grep -qx MenuBar=Disabled /home/arkade/.config/dolphinrc &&
    grep -q ^Version= /home/arkade/.config/dolphinrc'
check "previous build kept to go back to" 'test "$(bootc status --json | jq -r .status.rollback.image.imageDigest)" = '"'${before}'"
# What changed between the two builds, from their package lists, as the
# Portal shows it before the restart; asked as the user.
ssh_vm 'd=$(rpm-ostree status --json | jq -r "[.deployments[] | select(.booted | not)][0] | \"/ostree/deploy/\(.osname)/deploy/\(.checksum).\(.serial // 0)\"");
    runuser -u arkade -- /usr/libexec/arkadeos/changes "$d" /' > "${out}/changes.json" 2>&1 || true
check "changes between two builds readable" "echo '$(tr -d "'" < "${out}/changes.json" | tr '\n' ' ')' | jq -e '(.main | type == \"array\") and (.rest | type == \"number\")'"
if ! cmp -s "${out}/apps-before.txt" "${out}/apps-after.txt"; then
    comm -23 "${out}/apps-before.txt" "${out}/apps-after.txt" | grep -q . &&
        { echo "FAILED apps kept: $(comm -23 "${out}/apps-before.txt" "${out}/apps-after.txt" | tr '\n' ' ')" >> "${out}/update-path.txt"; failed=1; }
fi

# A build from the last 90 days, picked by its tag.
if [[ -n "${old_tag}" ]]; then
    old=$(skopeo inspect --no-creds --tls-verify=false --format '{{ .Digest }}' "docker://127.0.0.1:5000/arkadeos:${old_tag}")
    ssh_vm "arkadeos-update version ${old_tag} --yes" > "${out}/version.txt" 2>&1 || true
    ssh_vm 'systemctl reboot' || true
    sleep 40
    wait_ssh
    ssh_vm "timeout 600 systemctl is-system-running --wait" || true
    check "older build back by its tag" "test \"\$(bootc status --json | jq -r .status.booted.image.imageDigest)\" = '${old}' &&
        bootc status --json | jq -r .status.booted.image.image.image | grep -q ':${old_tag}\$'"
    check "user file kept going back" 'test -f /home/arkade/keep.txt'
fi
kill "$(cat "${out}/qemu.pid")" || true
cat "${out}/update-path.txt"
exit "${failed}"
