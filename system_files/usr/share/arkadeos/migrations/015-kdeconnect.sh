# 2026-12-25: KDE Connect is really off until it is switched on in the Portal;
# before, it ran on every machine. Who has a paired phone keeps it on.
if grep -qs '^\[' "${cfg}/kdeconnect/trusted_devices"; then
    arkadeos-kdeconnect on
fi
