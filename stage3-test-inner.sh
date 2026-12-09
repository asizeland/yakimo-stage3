#!/bin/sh
set -eu

ROOT=/out/stage3-extracted
[ -x "$ROOT/usr/bin/pkg" ] || { echo "extracted root has no static pkg" >&2; exit 1; }
[ ! -L "$ROOT/var/lib/pkg/cache" ] || { echo "artifact cache link survived" >&2; exit 1; }
[ ! -L "$ROOT/var/cache/pkg/sources" ] || { echo "source cache link survived" >&2; exit 1; }

bwrap --die-with-parent --unshare-all --bind "$ROOT" / \
    --proc /proc --dev /dev --tmpfs /run --tmpfs /tmp \
    --setenv PATH /usr/bin:/bin:/usr/sbin:/sbin --setenv HOME /root \
    -- /usr/bin/bash -ec '
        uname -a
        git --version
        ls --version | head -1
        /usr/bin/pkg --help >/dev/null
        /usr/bin/pkg db check
        . /etc/os-release
        test "$ID" = soupos
        test "$PRETTY_NAME" = SoupOS
        test "$(cat /etc/hostname)" = soupos
        test "$(readlink -f /lib/modules)" = /usr/lib/modules
        test "$(readlink -f /lib/firmware)" = /usr/lib/firmware
    '

[ -f "$ROOT/usr/lib/firmware/regulatory.db" ] || { echo "regulatory.db missing" >&2; exit 1; }
[ -f "$ROOT/usr/lib/firmware/regulatory.db.p7s" ] || { echo "regulatory.db signature missing" >&2; exit 1; }
find "$ROOT/usr/lib/firmware" -maxdepth 1 -name 'iwlwifi-*.ucode' -print -quit | grep -q . \
    || { echo "Intel Wi-Fi firmware missing" >&2; exit 1; }
[ -f "$ROOT/etc/dbus-1/system.d/wpa_supplicant.conf" ] \
    || { echo "wpa_supplicant D-Bus policy missing" >&2; exit 1; }
grep -q '^distribution = "SoupOS"$' "$ROOT/usr/lib/yakimo/stage3-build-info" \
    || { echo "stage 3 distribution identity missing" >&2; exit 1; }
grep -q '^package_manager = "Yakimo"$' "$ROOT/usr/lib/yakimo/stage3-build-info" \
    || { echo "stage 3 package-manager identity missing" >&2; exit 1; }

export YAKIMO_IMAGE_ROOT=$ROOT
mkdir -p /tmp/yakimo-bwrap
ln -sf /src/image/debian-bwrap.py /tmp/yakimo-bwrap/bwrap
export PATH=/tmp/yakimo-bwrap:$PATH
rm -rf "$ROOT/var/lib/pkg/cache" "$ROOT/var/cache/pkg/sources"
ln -s /cache/artifacts "$ROOT/var/lib/pkg/cache"
ln -s /cache/sources "$ROOT/var/cache/pkg/sources"
export PKG_ROOT=$ROOT
"$ROOT/usr/bin/pkg" install -y --recipe-tree /src/ports linux
"$ROOT/usr/bin/pkg" db check
grep -q '^CONFIG_CFG80211=m$' "$ROOT"/boot/config-*
grep -q '^CONFIG_MAC80211=m$' "$ROOT"/boot/config-*
grep -q '^CONFIG_IWLWIFI=m$' "$ROOT"/boot/config-*
grep -q '^CONFIG_IWLMVM=m$' "$ROOT"/boot/config-*
rm -f "$ROOT/var/lib/pkg/cache" "$ROOT/var/cache/pkg/sources"
mkdir -p "$ROOT/var/lib/pkg/cache" "$ROOT/var/cache/pkg/sources"
find "$ROOT/var/lib/pkg/build" -mindepth 1 -delete
