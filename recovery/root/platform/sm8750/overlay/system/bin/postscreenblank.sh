#!/system/bin/sh
# Arm Xiaomi Touch LPWG Double-Tap-to-Wake right before panel blank/suspend.
[ -x /system/bin/xiaomi_touch_dt2w ] && /system/bin/xiaomi_touch_dt2w >/dev/null 2>&1 || true
exit 0
