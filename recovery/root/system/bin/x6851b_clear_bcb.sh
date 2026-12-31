#!/system/bin/sh
# x6851b_clear_bcb.sh - clear the recovery BCB in the misc partition.
# Only the first 2048 bytes (struct bootloader_message) are zeroed. The MTK
# block at offset 0x800 (slot metadata, "BCAB") is left untouched.

LOG=/tmp/recovery.log
MISC=/dev/block/by-name/misc
[ -e "$MISC" ] || MISC=/dev/block/sdc1

log() {
    echo "$*" >> "$LOG" 2>/dev/null
    echo "$*" > /dev/kmsg 2>/dev/null
}

if [ ! -e "$MISC" ]; then
    log "E:x6851b_clear_bcb: misc device not found"
    exit 1
fi

if /system/bin/dd if=/dev/zero of="$MISC" bs=2048 count=1 conv=notrunc,fsync 2>/dev/null; then
    log "I:x6851b_clear_bcb: cleared BCB (misc offset 0, 2048 bytes) on $MISC"
else
    log "E:x6851b_clear_bcb: failed to clear BCB on $MISC"
    exit 1
fi

if /system/bin/dd if="$MISC" bs=32 count=1 2>/dev/null | /system/bin/od -An -tx1 2>/dev/null | /system/bin/tr -d ' \n' | /system/bin/grep -Eq '^0+$'; then
    log "I:x6851b_clear_bcb: BCB command area verified zero"
else
    log "W:x6851b_clear_bcb: BCB command area readback not all zero"
fi
exit 0
