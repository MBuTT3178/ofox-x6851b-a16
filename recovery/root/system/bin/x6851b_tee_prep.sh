#!/system/bin/sh
# Prepare the Trustonic registry for mcDriverDaemon in recovery (X6851B, A16).
#
# persist is mounted READ-ONLY and its mcRegistry copied to tmpfs, so the
# daemon (A16 args: --P1 /tmp/mcRegistry + -r for each existing .drbin) can
# never modify persist. A16 mcDriverDaemon has NO --sfs-reformat option.
# It sets ro.vendor.trustonic.ready itself once the TEE is up.

LOG=/tmp/recovery.log
log() { echo "I:x6851b_tee_prep: $*" >> "$LOG"; }
err() { echo "E:x6851b_tee_prep: $*" >> "$LOG"; }

PERSIST_SRC=/mnt/vendor/persist
REGISTRY_DST=/tmp/mcRegistry

mkdir -p "$PERSIST_SRC" "$REGISTRY_DST"
mount -t ext4 -o ro,nosuid,nodev,noatime /dev/block/by-name/persist "$PERSIST_SRC" 2>/dev/null || \
    mount -t ext4 -o ro /dev/block/by-name/persist "$PERSIST_SRC" 2>/dev/null || \
    err "persist mount failed; TEE registry unavailable"

if [ -d "$PERSIST_SRC/mcRegistry" ]; then
    cp -a "$PERSIST_SRC/mcRegistry/." "$REGISTRY_DST/"
    chown -R system:system "$REGISTRY_DST"
    chmod 0771 "$REGISTRY_DST"
    n=$(ls -1 "$REGISTRY_DST" 2>/dev/null | wc -l)
    log "registry copied: $n entries"
else
    err "persist/mcRegistry not found; TEE services may fail"
fi

# Always unmount persist read-only after copying.
umount "$PERSIST_SRC" 2>/dev/null || umount -l "$PERSIST_SRC" 2>/dev/null
rmdir "$PERSIST_SRC" 2>/dev/null

# Signal that the Trustonic TEE registry is prepared.
resetprop ro.vendor.trustonic.ready 1 2>/dev/null || true

exit 0
