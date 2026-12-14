#!/system/bin/sh
# Early supplier-first kernel module loader for tarostream-6.12.120 recovery.
#
# On tarostream-6.12.120, vendor_boot only ships the 102 base first-stage
# modules (clocks, SPMI, UFS, Gunyah, QRTR, smcinvoke, qseecom_proxy).
# USB (eud + dwc3-msm + PHYs), display (nvmem_qfprom + msm_drm), hardware keys
# (pm8941-pwrkey), ADSP/GLINK/UCSI, eSE/NFC, touch (xiaomi_touch + synaptics_tcm2),
# haptics, and MCA battery/charger live in /twrp_modules/6.12.120/ so recovery
# boots self-contained with zero kernel rebuild and works even if super/vendor_dlkm
# is unmounted or wiped.
#
# Modes:
#   usb_keys     - synchronous in "on init": Keys + I2C/SPI + USB PHYs + eud + dwc3-msm
#                  (must run before on property:ro.boot.usbcontroller=* UDC trigger!)
#   display_adsp - synchronous in "on fs" AFTER force_sysfs_fallback=1 and /firmware
#                  mount: GLINK/ADSP/eSE (qcom_q6v5_pas boots adsp.mdt immediately via
#                  ueventd fallback) + nvmem_qfprom + msm_drm (with /proc/cmdline params!)
#                  + wait for /dev/dri/card0 & panel0-backlight + miev + xiaomi_touch
#   async        - oneshot service started in "on fs": synaptics_tcm2 + haptics + battery

MODE="${1:-usb_keys}"
KVER="$(uname -r)"
MODDIR="/twrp_modules/6.12.120"
CMDLINE="$(cat /proc/cmdline 2>/dev/null || true)"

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

# Mirror Android libmodprobe behavior: forward <module>.<param>=<val> tokens
# from /proc/cmdline to insmod (critical for msm_drm.dsi_display0=..., mca_log.*, etc.).
cmdline_params_for() {
    base="${1%.ko}"
    u_name="$(echo "$base" | tr '-' '_')"
    d_name="$(echo "$base" | tr '_' '-')"
    out=""
    for tok in $CMDLINE; do
        case "$tok" in
            "${u_name}."*=*)
                out="$out ${tok#${u_name}.}"
                ;;
            "${d_name}."*=*)
                out="$out ${tok#${d_name}.}"
                ;;
        esac
    done
    echo "$out"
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
    params="$(cmdline_params_for "$ko")"
    if [ -n "$params" ]; then
        # Word-splitting on $params is intentional: each token is key=value from /proc/cmdline
        # shellcheck disable=SC2086
        if ! insmod "$MODDIR/$ko" $params 2>/dev/null; then
            log "WARN insmod $ko (with cmdline params) failed"
            return 1
        fi
    else
        if ! insmod "$MODDIR/$ko" 2>/dev/null; then
            log "WARN insmod $ko failed"
            return 1
        fi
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

wait_display_ready() {
    tries=0
    while [ "$tries" -lt 100 ]; do
        if [ -e /dev/dri/card0 ] && [ -e /sys/class/backlight/panel0-backlight/brightness ]; then
            log "display ready (/dev/dri/card0 + panel0-backlight) at uptime $(cut -d' ' -f1 /proc/uptime)s (waited $((tries * 50))ms)"
            return 0
        fi
        /system/bin/sleep 0.05
        tries=$((tries + 1))
    done
    log "WARN display wait timed out after 5s (card0=$(ls /dev/dri/card0 2>/dev/null || echo missing))"
    return 0
}

disable_encoder_idle_pc() {
    ipc_cnt=0
    for f in /sys/kernel/debug/dri/0/encoder*/idle_power_collapse; do
        [ -e "$f" ] || continue
        echo N > "$f" 2>/dev/null || true
        val="$(cat "$f" 2>/dev/null || echo ?)"
        log "msm_drm $(basename "$(dirname "$f")")/idle_power_collapse=$val"
        ipc_cnt=$((ipc_cnt + 1))
    done
    if [ "$ipc_cnt" -eq 0 ]; then
        log "WARN no /sys/kernel/debug/dri/0/encoder*/idle_power_collapse nodes found"
    fi
}

configure_display_stability() {
    # Pin MDSS/SDE CESTA runtime PM to 'on' (pm_runtime_forbid) so pm_runtime_put_sync
    # never triggers sde_cesta_resource_disable() Mode-2 GDSC collapse in recovery
    # (which fails -EBUSY status:0x0 without Android SDM/HWC composer).
    for pc in /sys/devices/platform/soc/ae00000.qcom,mdss_mdp/power/control \
              /sys/bus/platform/drivers/sde_cesta/*/power/control; do
        if [ -w "$pc" ]; then
            echo on > "$pc" 2>/dev/null || true
            log "runtime_pm $(basename "$(dirname "$(dirname "$pc")")")=$(cat "$pc" 2>/dev/null || echo ?)"
        fi
    done

    mkdir -p /sys/kernel/debug 2>/dev/null || true
    if ! grep -q ' /sys/kernel/debug ' /proc/mounts 2>/dev/null; then
        mount -t debugfs debugfs /sys/kernel/debug 2>/dev/null || true
    fi

    tries=0
    while [ "$tries" -lt 40 ]; do
        if [ -e /sys/kernel/debug/dri/0/debug/panic ]; then
            for _f in /sys/kernel/debug/dri/0/encoder*/idle_power_collapse; do
                if [ -e "$_f" ]; then
                    break 2
                fi
            done
        fi
        /system/bin/sleep 0.05
        tries=$((tries + 1))
    done

    # Disable sde_dbg panic-on-error (defaults to 1 under debugpolicy=0x20)
    if [ -w /sys/kernel/debug/dri/0/debug/panic ]; then
        echo 0 > /sys/kernel/debug/dri/0/debug/panic 2>/dev/null || true
        log "msm_drm debug/panic=$(cat /sys/kernel/debug/dri/0/debug/panic 2>/dev/null || echo ?)"
    else
        log "WARN /sys/kernel/debug/dri/0/debug/panic not writable"
    fi

    # Disable SDE encoder idle power collapse (idle_pc_enabled=false)
    disable_encoder_idle_pc
}

case "$MODE" in
    usb_keys)
        log "start usb_keys bringup for $KVER at uptime $(cut -d' ' -f1 /proc/uptime)s"
        load_list "phase1_usb_keys.load"
        log "usb_keys ready (eud + dwc3-msm + keys) at uptime $(cut -d' ' -f1 /proc/uptime)s"
        ;;
    display_adsp)
        log "start display_adsp bringup for $KVER at uptime $(cut -d' ' -f1 /proc/uptime)s"
        load_list "phase2_glink_adsp_ese.load"
        load_list "phase3_display.load"
        # Load touch core dependencies synchronously (~5ms) before async SPI probe.
        load_one "miev.ko" || true
        load_one "xiaomi_touch.ko" || true
        # Ensure DRM card0 & panel0-backlight exist before /system/bin/recovery starts minui!
        wait_display_ready
        configure_display_stability
        setprop twrp.early_modules.loaded 1
        log "display_adsp complete at uptime $(cut -d' ' -f1 /proc/uptime)s"
        ;;
    core)
        log "start core bringup for $KVER at uptime $(cut -d' ' -f1 /proc/uptime)s"
        load_list "phase1_usb_keys.load"
        load_list "phase2_glink_adsp_ese.load"
        load_list "phase3_display.load"
        load_one "miev.ko" || true
        load_one "xiaomi_touch.ko" || true
        wait_display_ready
        configure_display_stability
        setprop twrp.early_modules.loaded 1
        log "core complete at uptime $(cut -d' ' -f1 /proc/uptime)s"
        ;;
    async)
        log "start async touch+haptics+battery at uptime $(cut -d' ' -f1 /proc/uptime)s"
        # Direct firmware load from /lib/firmware/synaptics_spi_dada_00.img (~0.8s SPI probe)
        load_one "miev.ko" || true
        load_one "xiaomi_touch.ko" || true
        load_one "synaptics_tcm2.ko" || true
        log "synaptics_tcm2 probe done at uptime $(cut -d' ' -f1 /proc/uptime)s"
        if [ -x /system/bin/xiaomi_touch_dt2w ]; then
            /system/bin/xiaomi_touch_dt2w >/dev/null 2>&1 && log "xiaomi_touch_dt2w armed (Touch_Doubletap_Mode=1)" || log "WARN xiaomi_touch_dt2w failed"
        fi

        # Re-disable SDE encoder idle_pc AFTER recovery's ~3.9s cont_splash handoff
        # (sde_crtc_disable resets idle_pc_enabled=true at sde_crtc.c:6052).
        disable_encoder_idle_pc

        # Haptics (MCA dependency closure + qcom-hv-haptics) + dada LRA tuning + battery/charger
        load_list "phase5_haptics.load"
        if [ -d /sys/class/qcom-haptics ]; then
            echo 8200 > /sys/class/qcom-haptics/fifo_vmax 2>/dev/null || true
            echo 1700 > /sys/class/qcom-haptics/mi_f0_ctrl 2>/dev/null || true
        fi
        disable_encoder_idle_pc
        setprop twrp.async_modules.loaded 1
        log "async touch+haptics+battery complete at uptime $(cut -d' ' -f1 /proc/uptime)s"
        ;;
    *)
        log "unknown mode: $MODE"
        exit 1
        ;;
esac

exit 0
