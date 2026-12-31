#!/system/bin/sh
# Prepare the Trustonic registry for mcDriverDaemon in recovery (X6851B, A16).
#
# persist is mounted READ-ONLY and its mcRegistry copied to tmpfs, so the
# daemon (A16 args: --P1 /tmp/mcRegistry + -r for each existing .drbin) can
# never modify persist. A16 mcDriverDaemon has NO --sfs-reformat option.
# It sets ro.vendor.trustonic.ready=true itself once the TEE is up.

LOG=/tmp/recovery.log
klog() { echo "x6851b_tee_prep: $*" > /dev/kmsg 2>/dev/null; }
log() { echo "I:x6851b_tee_prep: $*" >> "$LOG" 2>/dev/null; klog "$*"; }
err() { echo "E:x6851b_tee_prep: $*" >> "$LOG" 2>/dev/null; klog "ERROR: $*"; }

log "start (selinux=$(cat /sys/fs/selinux/enforce 2>/dev/null))"

PERSIST_SRC=/mnt/vendor/persist
REGISTRY_DST=/tmp/mcRegistry
mkdir -p "$PERSIST_SRC" "$REGISTRY_DST"

if mount -t ext4 -o ro,nosuid,nodev,noatime /dev/block/by-name/persist "$PERSIST_SRC" 2>/dev/null || \
   mount -t ext4 -o ro /dev/block/by-name/persist "$PERSIST_SRC" 2>/dev/null; then
    log "persist mounted ro"
else
    err "persist mount failed; TEE registry unavailable"
fi

rc=0
if [ -d "$PERSIST_SRC/mcRegistry" ]; then
    rm -rf "$REGISTRY_DST"/* 2>/dev/null
    if cp -a "$PERSIST_SRC/mcRegistry/." "$REGISTRY_DST/" 2>/dev/null; then
        chown -R system:system "$REGISTRY_DST" 2>/dev/null
        chmod 0771 "$REGISTRY_DST" 2>/dev/null
        n=$(ls -1 "$REGISTRY_DST" 2>/dev/null | wc -l)
        log "registry copied: $n entries"
    else
        err "registry copy failed"
        rc=1
    fi
else
    err "persist/mcRegistry not found; TEE services may fail"
    rc=1
fi

# Always unmount persist read-only after copying.
umount "$PERSIST_SRC" 2>/dev/null || umount -l "$PERSIST_SRC" 2>/dev/null
rmdir "$PERSIST_SRC" 2>/dev/null

# The stock Trustonic Gatekeeper HAL saves failure_records.dat to
# /mnt/vendor/persist/mcRegistry after every verify. Recovery does not keep
# persist mounted, and if that fopen fails TeeSession::Verify returns error 1
# and Gatekeeper::verify returns AStatus_fromStatus(-1) even though TEE verify
# succeeded, so OrangeFox never gets the HardwareAuthToken and keystore2
# rejects unwrapSyntheticPasswordBlob. Provide a writable tmpfs directory at
# that path (fresh on each recovery boot) so saveFile() succeeds.
mkdir -p /mnt/vendor/persist/mcRegistry 2>/dev/null
# init runs with a restrictive umask, so mkdir -p can leave the parent 0700;
# Gatekeeper runs as uid 1000 (system) and must traverse it to save the file.
chmod 0755 /mnt/vendor /mnt/vendor/persist 2>/dev/null
chmod 0777 /mnt/vendor/persist/mcRegistry 2>/dev/null
log "prepared /mnt/vendor/persist/mcRegistry for gatekeeper failure_records"

# mcDriverDaemon also expects /data/vendor/mcRegistry/{TbStorage,tee-ps}
# (owned by system). /data is not mountable/decrypted yet in recovery, so
# provide writable tmpfs-backed dirs; the daemon can create its Store_0.tf.
mkdir -p /data/vendor/mcRegistry/TbStorage /data/vendor/mcRegistry/tee-ps 2>/dev/null
chown -R system:system /data/vendor/mcRegistry 2>/dev/null
chmod 0771 /data/vendor/mcRegistry 2>/dev/null
chmod 0700 /data/vendor/mcRegistry/TbStorage /data/vendor/mcRegistry/tee-ps 2>/dev/null

# Deliberately do NOT set ro.vendor.trustonic.ready here: mcDriverDaemon sets
# it to "true" once the TEE session is actually ready.
log "done rc=$rc trustonic.ready='$(getprop ro.vendor.trustonic.ready)'"
exit $rc
