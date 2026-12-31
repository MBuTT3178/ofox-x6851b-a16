#!/bin/sh
# stamp-recovery-props.sh — called from BOARD_RECOVERY_IMAGE_PREPARE after the
# recovery root is assembled and before mkbootfs.
#
# Usage: stamp-recovery-props.sh <TARGET_RECOVERY_ROOT_OUT>
#
# Stamps the eng bring-up prop.default keys (same OS version / patch level as
# the installed Android so Trustonic KeyMint accepts existing key blobs),
# replaces existing keys with sed and appends missing ones, neutralizes the
# duplicate init.recovery.service.rc / init.recovery.hlthchrg.rc (which would
# redefine `service recovery` / `service charger /charger -r`), and verifies
# required files are present.

set -eu

root=${1:?}
prop="$root/prop.default"
test -f "$prop" || { echo "E: stamp: $prop not found" >&2; exit 1; }

# ── Stamp / replace keys ────────────────────────────────────────────────
set_kv() {
    n=${1%%=*}
    v=${1#*=}
    if grep -q "^${n}=" "$prop"; then
        sed -i "s/^${n}=.*/${n}=${v}/" "$prop"
    else
        printf '%s=%s\n' "$n" "$v" >> "$prop"
    fi
}

# Version / patch (match installed Android: release 16, SPL 2026-07-01)
set_kv ro.build.version.release=16
set_kv ro.build.version.release_or_codename=16
set_kv ro.build.version.security_patch=2026-07-01
set_kv ro.vendor.build.security_patch=2026-07-01

# API levels
set_kv ro.board.api_level=31
set_kv ro.vendor.api_level=31
set_kv ro.board.first_api_level=31
set_kv ro.product.first_api_level=36

# Bring-up: adb without RSA authorization, root, from early boot
set_kv ro.secure=1
set_kv ro.adb.secure=0
set_kv ro.debuggable=1
set_kv persist.sys.usb.config=adb

# Crypto / TEE
set_kv ro.crypto.state=encrypted
set_kv ro.crypto.type=file
set_kv ro.hardware.gatekeeper=trustonic
set_kv ro.hardware.kmsetkey=trustonic
set_kv ro.vendor.mtk_trustonic_tee_support=1

# USB VID/PIDs: stock MediaTek/Transsion IDs used on the verified X6851B
# recovery; Android's default 18D1:D001 did not enumerate reliably.
set_kv ro.recovery.usb.vid=0E8D
set_kv ro.recovery.usb.adb.pid=201C
set_kv ro.recovery.usb.fastboot.pid=4EE0

# Do NOT set ro.hardware — it comes from bootconfig androidboot.hardware=mt6855.

# ── Neutralize duplicate init.recovery.service.rc / hlthchrg.rc ─────────
# OrangeFox etc/Android.mk installs init.recovery.service.rc (defines
# `service recovery`) and init.recovery.hlthchrg.rc (defines
# `service charger /charger -r`) to TARGET_ROOT_OUT; both are copied into
# TARGET_RECOVERY_ROOT_OUT before our device root overlay (Makefile line 2881).
# Our device copies (comment-only) overwrite them. As belt-and-braces, also
# neutralize here in case the overlay order changes.
for f in init.recovery.service.rc init.recovery.hlthchrg.rc; do
    p="$root/$f"
    if [ -f "$p" ]; then
        printf '# neutralized by stamp-recovery-props.sh\n' > "$p"
        echo "I: stamp: neutralized $f"
    fi
done

# ── Verify required files ───────────────────────────────────────────────
for f in \
    init.recovery.mt6855.rc \
    init.recovery.usb.rc \
    system/etc/recovery.fstab \
    system/etc/twrp.flags \
    system/bin/x6851b_slot_symlinks.sh \
    system/bin/x6851b_tee_prep.sh \
    system/bin/x6851b_prepdecrypt.sh \
    system/etc/init/servicemanager.recovery.rc \
    system/etc/init/android.hardware.boot-service.mtk_recovery.rc \
    system/etc/init/android.hardware.health-service.example_recovery.rc \
    system/etc/init/hwservicemanager.rc \
    vendor/bin/mcDriverDaemon \
    vendor/bin/hw/android.hardware.gatekeeper-service.trustonic \
    vendor/bin/hw/android.hardware.security.keymint@3.0-service.trustonic \
    vendor/bin/hw/vendor.trustonic.tee-service \
    vendor/etc/ueventd.rc \
    vendor/etc/vintf/manifest.xml \
; do
    if [ ! -e "$root/$f" ]; then
        echo "E: stamp: required file missing: $f" >&2
        exit 1
    fi
done

echo "I: stamp: prop.default keys stamped; required files present"
