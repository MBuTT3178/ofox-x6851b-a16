#!/system/bin/sh
# x6851b_logdump.sh - snapshot recovery diagnostics to persistent raw storage
# every 2 seconds while OrangeFox is running.
# Primary target: expdb partition (offset 0). Backup: misc at offset 0x30000
# (far past the 2048-byte BCB and MTK BCAB block at 0x800). Snapshot capped at
# 200 KiB. Also clears BCB from uptime >= 6 s so force-restart returns to Android.

LOG=/tmp/recovery.log
SNAP=/tmp/ofox_snapshot.txt
MISC=/dev/block/by-name/misc
[ -e "$MISC" ] || MISC=/dev/block/sdc1
EXP=/dev/block/by-name/expdb
[ -e "$EXP" ] || EXP=/dev/block/sdc3

seq=0
while true; do
    seq=$((seq + 1))
    {
        echo "=== OFOX_SNAPSHOT v2 seq=$seq uptime=$(cat /proc/uptime 2>/dev/null) ==="
        echo "--- selinux enforce ---"
        cat /sys/fs/selinux/enforce 2>/dev/null
        echo
        echo "--- misc first 4096 bytes hex ---"
        dd if="$MISC" bs=4096 count=1 2>/dev/null | od -An -tx1 | tr -d '\n'
        echo
        echo "--- recovery.log ---"
        cat "$LOG" 2>/dev/null
        echo
        echo "--- props ---"
        getprop 2>/dev/null
        echo "--- ps ---"
        ps -A 2>/dev/null
        echo "--- usb ---"
        ls -l /sys/class/udc 2>&1
        echo "state: $(cat /sys/class/udc/musb-hdrc/state 2>&1)"
        echo "cmode: $(cat /sys/class/udc/musb-hdrc/device/cmode 2>&1)"
        echo "cmode2: $(cat /sys/devices/platform/soc/mt_usb/musb-hdrc/cmode 2>&1)"
        echo "kernel_init_done: $(cat /sys/module/musb_hdrc/parameters/kernel_init_done 2>&1)"
        echo "soft_connect: $(cat /sys/class/udc/musb-hdrc/soft_connect 2>&1)"
        ls -l /config/usb_gadget/g1 2>&1
        echo "UDC: $(cat /config/usb_gadget/g1/UDC 2>&1)"
        for f in idVendor idProduct bcdDevice bcdUSB os_desc/use os_desc/b_vendor_code os_desc/qw_sign strings/0x409/serialnumber strings/0x409/manufacturer strings/0x409/product configs/b.1/MaxPower configs/b.1/bmAttributes configs/b.1/strings/0x409/configuration; do echo "$f: $(cat /config/usb_gadget/g1/$f 2>&1)"; done
        ls -l /config/usb_gadget/g1/configs/b.1 2>&1
        ls -l /config/usb_gadget/g1/os_desc 2>&1
        ls -l /dev/usb-ffs/adb 2>&1
        echo "mounts: $(grep -E 'usb-ffs|configfs' /proc/mounts 2>&1)"
        echo "hwservicemanager.disabled: $(getprop hwservicemanager.disabled 2>&1)"
        echo "--- tee ---"
        ls -l /dev/mobicore /dev/mobicore-user 2>&1
        ls -l /tmp/mcRegistry 2>&1
        ls -l /data/vendor/mcRegistry /data/vendor/mcRegistry/TbStorage /data/vendor/mcRegistry/tee-ps 2>&1
        echo "--- dmesg (VINTF spam filtered) ---"
        dmesg 2>/dev/null | grep -v -E 'getFrameworkHalManifest|NULL VINTF MANIFEST|VINTF parse error: Cannot add manifest fragment /system/etc/vintf/manifest/android.hardware.(health-service.example|boot-service.mtk).xml' | tail -n 500
        echo "--- logcat tail 400 ---"
        logcat -d -v threadtime -t 400 2>/dev/null
        echo "=== END SNAPSHOT seq=$seq ==="
    } > "$SNAP" 2>&1

    SIZE=$(stat -c %s "$SNAP" 2>/dev/null)
    [ -n "$SIZE" ] || SIZE=0
    SRC="$SNAP"
    if [ "$SIZE" -gt 204800 ]; then
        dd if="$SNAP" of="$SNAP.cap" bs=204800 count=1 2>/dev/null
        SRC="$SNAP.cap"
    fi

    if [ -e "$EXP" ]; then
        dd if="$SRC" of="$EXP" bs=4096 conv=notrunc,fsync 2>/dev/null
    fi
    if [ -e "$MISC" ]; then
        dd if="$SRC" of="$MISC" bs=4096 seek=48 conv=notrunc,fsync 2>/dev/null
    fi

    UP=$(cut -d. -f1 /proc/uptime 2>/dev/null)
    [ -n "$UP" ] || UP=0
    if [ "$UP" -ge 6 ] && [ -e "$MISC" ]; then
        dd if=/dev/zero of="$MISC" bs=2048 count=1 conv=notrunc,fsync 2>/dev/null
    fi
    sleep 2
done
