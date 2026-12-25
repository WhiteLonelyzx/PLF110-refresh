#!/system/bin/sh
logcat -d -t 300 2>/dev/null | grep -iE "displaymode|setActiveMode|145|refresh" | tail -n 20
echo "--- dmesg ---"
dmesg | grep -E "not support dst mode|mode_change" | tail -n 6
