#!/system/bin/sh
# Early supplier-first kernel module loader for tarostream-6.12.120 recovery.
#
# On tarostream-6.12.120, vendor_boot only ships the 102 base first-stage
# modules (clocks, SPMI, UFS, Gunyah, QRTR, smcinvoke, qseecom_proxy).
# USB (dwc3-msm + PHYs), display (msm_drm), hardware keys (pm8941-pwrkey),
# ADSP/GLINK/UCSI, eSE/NFC, touch (xiaomi_touch + synaptics_tcm2), and haptics
# live in /twrp_modules/6.12.120/ so recovery boots self-contained with zero
# kernel rebuild and works even if super/vendor_dlkm is unmounted or wiped.
#
# Modes:
#   core  - synchronous in "on init": Keys + USB + GLINK/ADSP/eSE + msm_drm + xiaomi_touch
#   async - oneshot service started in "on init": synaptics_tcm2 + MCA/qcom-hv-haptics

MODE="${1:-core}"
KVER="$(uname -r)"
MODDIR="/twrp_modules/6.12.120"

log() {
    echo "I:load-recovery-modules[$MODE]: $1" >> /tmp/recovery.log 2>/dev/null || true
    echo "I:load-recovery-modules[$MODE]: $1" > /dev/kmsg 2>/dev/null || true
}

# Only activate on Linux 6.12.x; preserve stock 6.6 fallback path untouched.
case "$KVER" in
    6.12.*) ;;
    *)
        log "kernel $KVER is not 6.12.x, skipping bundled 6.12.120 modules"
        exit 0
        ;;
esac

if [ ! -d "$MODDIR" ]; then
    log "module directory $MODDIR missing"
    exit 0
fi

is_loaded() {
    modname="$(echo "${1%.ko}" | tr '-' '_')"
    grep -q "^${modname} " /proc/modules 2>/dev/null
}

load_one() {
    ko="$1"
    [ -n "$ko" ] || return 0
    if is_loaded "$ko"; then
        return 0
    fi
    if [ ! -f "$MODDIR/$ko" ]; then
        log "MISSING $ko"
        return 1
    fi
    if ! insmod "$MODDIR/$ko" 2>/dev/null; then
        log "WARN insmod $ko failed"
        return 1
    fi
    return 0
}

load_list() {
    list_file="$MODDIR/$1"
    [ -f "$list_file" ] || return 0
    ok=0
    fail=0
    while IFS= read -r ko; do
        [ -n "$ko" ] || continue
        if load_one "$ko"; then
            ok=$((ok + 1))
        else
            fail=$((fail + 1))
        fi
    done < "$list_file"
    log "$1: ok=$ok fail=$fail at uptime $(cut -d' ' -f1 /proc/uptime)s"
}

case "$MODE" in
    core)
        log "start core module bringup for $KVER at uptime $(cut -d' ' -f1 /proc/uptime)s"
        load_list "phase1_usb_keys.load"
        load_list "phase2_glink_adsp_ese.load"
        load_list "phase3_display.load"
        # Load touch core dependencies synchronously (~5ms) before async SPI probe.
        load_one "miev.ko" || true
        load_one "xiaomi_touch.ko" || true
        setprop twrp.early_modules.loaded 1
        log "core ready (/dev/dri/card0 + dwc3-msm + keys) at uptime $(cut -d' ' -f1 /proc/uptime)s"
        ;;
    async)
        log "start async touch+haptics at uptime $(cut -d' ' -f1 /proc/uptime)s"
        # Direct firmware load from /lib/firmware/synaptics_spi_dada_00.img (~1.0s SPI probe)
        load_one "miev.ko" || true
        load_one "xiaomi_touch.ko" || true
        load_one "synaptics_tcm2.ko" || true
        log "synaptics_tcm2 probe done at uptime $(cut -d' ' -f1 /proc/uptime)s"

        # Haptics (MCA dependency closure + qcom-hv-haptics) + dada LRA tuning
        load_list "phase5_haptics.load"
        if [ -d /sys/class/qcom-haptics ]; then
            echo 8200 > /sys/class/qcom-haptics/fifo_vmax 2>/dev/null || true
            echo 1700 > /sys/class/qcom-haptics/mi_f0_ctrl 2>/dev/null || true
        fi
        setprop twrp.async_modules.loaded 1
        log "async touch+haptics complete at uptime $(cut -d' ' -f1 /proc/uptime)s"
        ;;
    *)
        log "unknown mode: $MODE"
        exit 1
        ;;
esac

exit 0
