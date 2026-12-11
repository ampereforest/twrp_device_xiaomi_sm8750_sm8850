#!/system/bin/sh
# Low-latency launcher for Xiaomi THP touch_report daemon.
# Uses ramdisk-pinned libraries under /twrplib when available so stock /odm or
# /vendor mounts never break linking, and starts immediately once
# /dev/xiaomi-touch appears (eliminating the ~10s touch-init delay).

export LD_LIBRARY_PATH=/twrplib/odm:/twrplib/vendor:/odm/lib64:/vendor/lib64:/system/lib64:/sbin

log() {
    echo "I:touch-launch: $1" >> /tmp/recovery.log 2>/dev/null || true
    echo "I:touch-launch: $1" > /dev/kmsg 2>/dev/null || true
}

tries=0
while [ ! -e /dev/xiaomi-touch ] && [ "$tries" -lt 120 ]; do
    /system/bin/sleep 0.05
    tries=$((tries + 1))
done

if [ -e /dev/xiaomi-touch ]; then
    log "/dev/xiaomi-touch ready at uptime $(cut -d' ' -f1 /proc/uptime)s (waited $((tries * 50))ms)"
else
    log "WARNING: /dev/xiaomi-touch missing after 6s, launching touch_report anyway"
fi

exec /odm/bin/touch_report
