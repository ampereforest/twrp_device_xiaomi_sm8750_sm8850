#!/system/bin/sh
# Re-arm Xiaomi Touch LPWG Double-Tap-to-Wake after panel resume.
[ -x /system/bin/xiaomi_touch_dt2w ] && /system/bin/xiaomi_touch_dt2w >/dev/null 2>&1 || true
exit 0
